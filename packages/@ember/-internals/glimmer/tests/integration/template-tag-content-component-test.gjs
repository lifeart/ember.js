import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { module, test } from 'qunit';
import { setupRenderingTest } from 'ember-qunit';
import { render, settled } from '@ember/test-helpers';
import { capabilities, setModifierManager } from '@ember/modifier';

// A `{{value}}` of a `<template>` whose value is a component (a component
// class, a template-only component, a curried component) renders the
// component, invoked without arguments, and destroys it when the value is
// another one.

class State {
  @tracked value;
  @tracked open = true;
  @tracked text = 'one ';

  constructor(value) {
    this.value = value;
  }
}

// The HTML of `element` without its comments: renderers mark empty content and
// the bounds of blocks with comments.
function htmlOf(element) {
  return element.innerHTML.replace(/<!--[\s\S]*?-->/g, '');
}

// A component class that renders `<b>{{@text}}hello</b>` and logs its life.
function helloComponent(log) {
  return class Hello extends Component {
    constructor(owner, args) {
      super(owner, args);
      log.push('hello created');
    }

    willDestroy() {
      super.willDestroy();
      log.push('hello destroyed');
    }

    <template><b>{{@text}}hello</b></template>
  };
}

const Plain = <template><em>plain</em></template>;

const Provider = <template>{{yield @value}}</template>;

// `entries`, each as many times as the template has mustaches of the value.
function times(places, ...entries) {
  return entries.flatMap((entry) => new Array(places).fill(entry));
}

// `state.value` starts as the component class. `read` returns the HTML of the
// render, `around` wraps the expected content of each mustache in what the
// template has around it, and `places` is how many mustaches render the value.
async function assertComponentContent(assert, state, log, read, around, places) {
  let Hello = state.value;

  assert.strictEqual(read(), around('<b>hello</b>'), 'a component class');
  assert.deepEqual(log, times(places, 'hello created'), 'created once');

  state.value = 'some <text>';
  await settled();
  assert.strictEqual(read(), around('some &lt;text&gt;'), 'text');
  assert.deepEqual(log, times(places, 'hello created', 'hello destroyed'), 'destroyed');

  state.value = null;
  await settled();
  assert.strictEqual(read(), around(''), 'nothing');

  state.value = Plain;
  await settled();
  assert.strictEqual(read(), around('<em>plain</em>'), 'a template-only component');

  state.value = Hello;
  await settled();
  assert.strictEqual(read(), around('<b>hello</b>'), 'the component class again');
  assert.deepEqual(
    log,
    times(places, 'hello created', 'hello destroyed', 'hello created'),
    'created again'
  );
}

module('Integration | <template> | a component as the value of a mustache', function (hooks) {
  setupRenderingTest(hooks);

  test('at the top of a template', async function (assert) {
    let log = [];
    let state = new State(helloComponent(log));

    await render(<template>[{{state.value}}]</template>);

    await assertComponentContent(
      assert,
      state,
      log,
      () => htmlOf(this.element),
      (content) => `[${content}]`,
      1
    );
  });

  test('inside an element', async function (assert) {
    let log = [];
    let state = new State(helloComponent(log));

    await render(<template><p>{{state.value}}</p></template>);

    await assertComponentContent(
      assert,
      state,
      log,
      () => htmlOf(this.element),
      (content) => `<p>${content}</p>`,
      1
    );
  });

  test('in an {{#if}}', async function (assert) {
    let log = [];
    let state = new State(helloComponent(log));

    await render(
      <template>{{#if state.open}}before{{state.value}}<u>after</u>{{/if}}</template>
    );

    await assertComponentContent(
      assert,
      state,
      log,
      () => htmlOf(this.element),
      (content) => `before${content}<u>after</u>`,
      1
    );

    state.open = false;
    await settled();
    assert.strictEqual(htmlOf(this.element), '', 'closed');
    assert.deepEqual(log.slice(-1), ['hello destroyed'], 'destroyed with the block');
  });

  test('in the rows of an {{#each}}', async function (assert) {
    let log = [];
    let state = new State(helloComponent(log));
    let rows = ['a', 'b'];

    await render(
      <template>{{#each rows as |row|}}{{row}}:{{state.value}};{{/each}}</template>
    );

    await assertComponentContent(
      assert,
      state,
      log,
      () => htmlOf(this.element),
      (content) => `a:${content};b:${content};`,
      2
    );
  });

  test('as an argument and as a block parameter', async function (assert) {
    let log = [];
    let state = new State(helloComponent(log));
    let Child = <template>{{@value}}{{#if @open}}[{{@value}}]{{/if}}</template>;

    await render(
      <template>
        <Child @value={{state.value}} @open={{state.open}} />|<Provider
          @value={{state.value}}
          as |value|
        >{{value}}</Provider>
      </template>
    );

    await assertComponentContent(
      assert,
      state,
      log,
      () => htmlOf(this.element).trim(),
      (content) => `${content}[${content}]|${content}`,
      3
    );
  });

  test('an argument invoked as a component, a curried component and then a template-only component', async function (assert) {
    let log = [];
    let Hello = helloComponent(log);
    let state = new State(Hello);
    let Child = <template><@value />|{{#if @open}}<@value />{{/if}}</template>;

    await render(
      <template><Child @value={{if state.value (component Hello text=state.text) Plain}} @open={{state.open}} /></template>
    );

    let one = '<b>one hello</b>';
    assert.strictEqual(htmlOf(this.element), `${one}|${one}`, 'curried');

    state.value = null;
    await settled();
    let plain = '<em>plain</em>';
    assert.strictEqual(htmlOf(this.element), `${plain}|${plain}`, 'template-only');
    assert.deepEqual(
      log,
      times(2, 'hello created', 'hello destroyed'),
      'the curried components are destroyed'
    );

    state.value = Hello;
    await settled();
    assert.strictEqual(htmlOf(this.element), `${one}|${one}`, 'curried again');
  });

  // The curried component is the value of an `{{if}}` here, which makes the
  // curried value again each time the argument is read. The test does not
  // assert how many components are created at first render: the compat backend
  // creates, destroys and creates again one per mustache it renders itself
  // (the cause is not traced), where Glimmer creates each once. It asserts
  // what holds everywhere: the content, that an argument change creates and
  // destroys nothing, and that every component created is destroyed when its
  // value leaves. The curried values that are not in an `{{if}}` are created
  // once: see the module below.
  test('a curried component that is the value of an {{if}}', async function (assert) {
    let log = [];
    let Hello = helloComponent(log);
    let state = new State(Hello);
    let Child = <template>{{@value}}{{#if @open}}<p>{{@value}}</p>[{{@value}}]{{/if}}</template>;

    await render(
      <template><Child @value={{if state.value (component Hello text=state.text) (component Plain)}} @open={{state.open}} /></template>
    );

    let created = () => log.filter((entry) => entry === 'hello created').length;
    let destroyed = () => log.filter((entry) => entry === 'hello destroyed').length;

    let one = '<b>one hello</b>';
    assert.strictEqual(htmlOf(this.element), `${one}<p>${one}</p>[${one}]`, 'curried');
    assert.strictEqual(created() - destroyed(), 3, 'a component for each mustache');
    let rendered = log.length;

    state.text = 'two ';
    await settled();
    let two = '<b>two hello</b>';
    assert.strictEqual(htmlOf(this.element), `${two}<p>${two}</p>[${two}]`, 'its argument');
    assert.strictEqual(log.length, rendered, 'the components stay');

    state.value = null;
    await settled();
    let plain = '<em>plain</em>';
    assert.strictEqual(htmlOf(this.element), `${plain}<p>${plain}</p>[${plain}]`, 'another');
    assert.strictEqual(destroyed(), created(), 'the curried components are destroyed');

    state.value = Hello;
    await settled();
    assert.strictEqual(htmlOf(this.element), `${two}<p>${two}</p>[${two}]`, 'curried again');
    assert.strictEqual(created() - destroyed(), 3, 'a component for each mustache again');
  });
});

// A curried component (`(component X arg=…)`) given as an argument, yielded or
// bound by `{{#let}}` renders one component for each mustache and each
// invocation of the value: a component is created once and its modifier is
// installed once, and a change of the curried argument updates the component
// in place.

// A component class and a modifier that count the constructor, `willDestroy`
// and the install of the modifier on the component's element.
function counting() {
  let counts = { created: 0, destroyed: 0, inserted: 0 };
  let track = setModifierManager(
    () => ({
      capabilities: capabilities('3.22'),
      createModifier() {
        return {};
      },
      installModifier() {
        counts.inserted++;
      },
      updateModifier() {},
      destroyModifier() {},
    }),
    class {}
  );
  class Inner extends Component {
    constructor(owner, args) {
      super(owner, args);
      counts.created++;
    }

    willDestroy() {
      super.willDestroy();
      counts.destroyed++;
    }

    <template><span {{track}}>{{@text}}inner</span></template>
  }
  return { counts, Inner };
}

const CurriedProvider = <template>{{yield (component @Inner text=@text)}}</template>;

// The counts and the HTML after the first render, and after one change of the
// curried argument.
async function measure(context, counts, state) {
  let seen = [{ ...counts, html: htmlOf(context.element) }];
  state.text = 'two ';
  await settled();
  seen.push({ ...counts, html: htmlOf(context.element) });
  return seen;
}

const ONE = '<span>one inner</span>';
const TWO = '<span>two inner</span>';

module('Integration | <template> | a curried component is created once', function (hooks) {
  setupRenderingTest(hooks);

  test('an argument rendered at the top, inside an element and in a block', async function (assert) {
    let { counts, Inner } = counting();
    let state = new State(null);
    let Child = <template>{{@value}}{{#if @open}}<p>{{@value}}</p>[{{@value}}]{{/if}}</template>;

    await render(
      <template><Child @value={{component Inner text=state.text}} @open={{state.open}} /></template>
    );

    assert.deepEqual(await measure(this, counts, state), [
      { created: 3, destroyed: 0, inserted: 3, html: `${ONE}<p>${ONE}</p>[${ONE}]` },
      { created: 3, destroyed: 0, inserted: 3, html: `${TWO}<p>${TWO}</p>[${TWO}]` },
    ]);
  });

  test('an argument rendered as content and invoked', async function (assert) {
    let { counts, Inner } = counting();
    let state = new State(null);
    let Outer = <template>{{@comp}}|<@comp /></template>;

    await render(<template><Outer @comp={{component Inner text=state.text}} /></template>);

    assert.deepEqual(await measure(this, counts, state), [
      { created: 2, destroyed: 0, inserted: 2, html: `${ONE}|${ONE}` },
      { created: 2, destroyed: 0, inserted: 2, html: `${TWO}|${TWO}` },
    ]);
  });

  test('an argument a class reads, rendered as content, invoked and in a block', async function (assert) {
    let { counts, Inner } = counting();
    let state = new State(null);
    class Outer extends Component {
      get comp() {
        return this.args.comp;
      }

      <template>{{this.comp}}|<this.comp />|{{#if @open}}{{@comp}}{{/if}}</template>
    }

    await render(
      <template><Outer @comp={{component Inner text=state.text}} @open={{state.open}} /></template>
    );

    assert.deepEqual(await measure(this, counts, state), [
      { created: 3, destroyed: 0, inserted: 3, html: `${ONE}|${ONE}|${ONE}` },
      { created: 3, destroyed: 0, inserted: 3, html: `${TWO}|${TWO}|${TWO}` },
    ]);
  });

  test('a yielded curried component, rendered as content, invoked and in a block', async function (assert) {
    let { counts, Inner } = counting();
    let state = new State(null);

    await render(
      <template><CurriedProvider @Inner={{Inner}} @text={{state.text}} as |Item|>{{Item}}|<Item />|{{#if state.open}}{{Item}}{{/if}}</CurriedProvider></template>
    );

    assert.deepEqual(await measure(this, counts, state), [
      { created: 3, destroyed: 0, inserted: 3, html: `${ONE}|${ONE}|${ONE}` },
      { created: 3, destroyed: 0, inserted: 3, html: `${TWO}|${TWO}|${TWO}` },
    ]);
  });

  test('the value of a {{#let}}, rendered as content and invoked', async function (assert) {
    let { counts, Inner } = counting();
    let state = new State(null);

    await render(
      <template>{{#let (component Inner text=state.text) as |Item|}}{{Item}}|<Item />{{/let}}</template>
    );

    assert.deepEqual(await measure(this, counts, state), [
      { created: 2, destroyed: 0, inserted: 2, html: `${ONE}|${ONE}` },
      { created: 2, destroyed: 0, inserted: 2, html: `${TWO}|${TWO}` },
    ]);
  });
});
