import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { module, test } from 'qunit';
import { setupRenderingTest } from 'ember-qunit';
import { render, settled } from '@ember/test-helpers';
import { nativeBuild } from './helper-result-build';

// What a helper returns is rendered as its text, whatever it is: a
// `{{helper …}}` or a `{{(helper …)}}` whose result is a component (a class, a
// template-only component, a curried component) or a function prints the
// string of the result, creates no component and calls no function. Only a
// value the template reads (a property, an argument, a block param) is invoked
// as a component.
//
// The native backend appends what a helper returns as dynamic content, like a
// value the template reads: a returned component is rendered and a returned
// function is called. Telling the two apart takes a mark on every helper call
// in content position, which the templates of every native app would carry,
// for a case where Glimmer prints the text of the value. There the tests state
// what native does (`nativeBuild`).

class State {
  @tracked value;

  constructor(value) {
    this.value = value;
  }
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

// A helper that returns its argument, and keeps it.
let picked = [];
function pick(value) {
  picked.push(value);
  return value;
}

module('Integration | <template> | the result of a helper as content', function (hooks) {
  setupRenderingTest(hooks);

  hooks.beforeEach(function () {
    picked = [];
  });

  test('a component class', async function (assert) {
    let log = [];
    let Hello = helloComponent(log);
    let state = new State(Hello);

    await render(<template>[{{pick state.value}}]<p>{{(pick state.value)}}</p></template>);

    let text = nativeBuild ? '[hello]hello' : `[${String(Hello)}]${String(Hello)}`;
    let created = nativeBuild ? ['hello created', 'hello created'] : [];
    assert.strictEqual(this.element.textContent, text, 'the content');
    assert.strictEqual(
      this.element.querySelectorAll('b').length,
      nativeBuild ? 2 : 0,
      'the components rendered'
    );
    assert.deepEqual(log, created, 'the components created');

    state.value = 'some text';
    await settled();
    assert.strictEqual(this.element.textContent, '[some text]some text', 'text');

    state.value = Hello;
    await settled();
    assert.strictEqual(this.element.textContent, text, 'the content again');
    assert.deepEqual(
      log,
      nativeBuild ? [...created, 'hello destroyed', 'hello destroyed', ...created] : [],
      'the components created and destroyed'
    );
  });

  test('a template-only component', async function (assert) {
    let state = new State(Plain);

    await render(<template>[{{pick state.value}}]<p>{{(pick state.value)}}</p></template>);

    assert.strictEqual(
      this.element.textContent,
      nativeBuild ? '[plain]plain' : `[${String(Plain)}]${String(Plain)}`,
      'the content'
    );
    assert.strictEqual(
      this.element.querySelectorAll('em').length,
      nativeBuild ? 2 : 0,
      'the components rendered'
    );
  });

  test('a curried component', async function (assert) {
    let log = [];
    let Hello = helloComponent(log);

    await render(<template>[{{pick (component Hello text="one ")}}]</template>);

    assert.notStrictEqual(picked.length, 0, 'the helper ran');
    assert.strictEqual(
      this.element.textContent,
      nativeBuild ? '[one hello]' : `[${String(picked[0])}]`,
      'the content'
    );
    assert.strictEqual(
      this.element.querySelectorAll('b').length,
      nativeBuild ? 1 : 0,
      'the components rendered'
    );
    assert.deepEqual(log, nativeBuild ? ['hello created'] : [], 'and created');
  });

  test('a helper without arguments', async function (assert) {
    let log = [];
    let Hello = helloComponent(log);
    let giveHello = () => Hello;

    await render(<template><p>{{(giveHello)}}</p></template>);

    assert.strictEqual(
      this.element.textContent,
      nativeBuild ? 'hello' : String(Hello),
      'the content'
    );
    assert.deepEqual(log, nativeBuild ? ['hello created'] : [], 'the components created');
  });

  test('a function in scope is a helper without arguments', async function (assert) {
    let log = [];
    let Hello = helloComponent(log);
    let giveHello = () => Hello;

    await render(<template>[{{giveHello}}]</template>);

    assert.strictEqual(
      this.element.textContent,
      nativeBuild ? '[hello]' : `[${String(Hello)}]`,
      'the content'
    );
    assert.deepEqual(log, nativeBuild ? ['hello created'] : [], 'the components created');
  });

  test('a function', async function (assert) {
    let calls = 0;
    let shout = () => {
      calls++;
      return 'called';
    };
    let state = new State(shout);

    await render(<template>[{{pick state.value}}]<p>{{(pick state.value)}}</p></template>);

    assert.strictEqual(
      this.element.textContent,
      nativeBuild ? '[called]called' : `[${String(shout)}]${String(shout)}`,
      'the content'
    );
    assert.strictEqual(calls, nativeBuild ? 2 : 0, 'the calls of the function');
  });

  test('as a block param it is a component', async function (assert) {
    let log = [];
    let Hello = helloComponent(log);
    let state = new State(Hello);

    await render(
      <template>
        {{#let (pick state.value) as |Value|}}[{{Value}}]<Value @text="one " />{{/let}}
      </template>
    );

    assert.strictEqual(
      this.element.innerHTML.replace(/<!--[\s\S]*?-->/g, '').trim(),
      '[<b>hello</b>]<b>one hello</b>',
      'rendered and invoked'
    );
    assert.deepEqual(log, ['hello created', 'hello created'], 'two components');
  });
});
