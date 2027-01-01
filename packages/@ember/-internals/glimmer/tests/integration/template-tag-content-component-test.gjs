import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { module, test } from 'qunit';
import { setupRenderingTest } from 'ember-qunit';
import { render, settled } from '@ember/test-helpers';

// A `{{value}}` of a `<template>` whose value is a component (a component
// class, a template-only component) renders the component, invoked without
// arguments, and destroys it when the value is another one.

class State {
  @tracked value;
  @tracked open = true;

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
});
