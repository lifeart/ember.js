// A dynamic component invocation follows its value: `<this.definition />`,
// `{{#component this.definition}}`, `<@definition />` and the value of a
// `{{#let}}`, in a `<template>` and in a template string. When the value
// changes, the component of the new value renders in the place of the old
// one, with the invocation's arguments and block; the old component is
// destroyed once and the new one is created once. The values are a class
// with a class-body `<template>`, a template-only `<template>`, a class with
// a template set by `setComponentTemplate`, a curried `(component)`, and
// `null` / `undefined`, which render nothing.
import Component from '@glimmer/component';
import { setComponentTemplate } from '@ember/component';
import { precompileTemplate } from '@ember/template-compilation';
import { tracked } from '@glimmer/tracking';
import { module, test } from 'qunit';
import { setupRenderingTest } from 'ember-qunit';
import { render, settled } from '@ember/test-helpers';

// How many components of each class were created and destroyed.
let counts = {};
function count(event) {
  counts[event] = (counts[event] ?? 0) + 1;
}

class Recorded extends Component {
  constructor(...args) {
    super(...args);
    count(`created ${this.constructor.label}`);
  }
  willDestroy() {
    super.willDestroy(...arguments);
    count(`destroyed ${this.constructor.label}`);
  }
}

class First extends Recorded {
  static label = 'first';
  <template>first({{@name}}{{@extra}}){{yield}}</template>
}

class Second extends Recorded {
  static label = 'second';
  <template>second({{@name}}{{@extra}}){{yield}}</template>
}

const TemplateOnly = <template>only({{@name}}{{@extra}}){{yield}}</template>;

const Registered = setComponentTemplate(
  precompileTemplate('registered({{@name}}{{@extra}}){{yield}}', { strictMode: true }),
  class extends Recorded {
    static label = 'registered';
  }
);

class State {
  @tracked definition = First;
}

// The component whose template has the invocation.
let host = null;
class Host extends Component {
  @tracked definition = First;

  constructor(...args) {
    super(...args);
    host = this;
  }
}

// [the invocation, what its block renders, in a `<template>`, in a template
// string]
const INVOCATIONS = [
  [
    '<this.definition />',
    'block',
    class extends Host {
      <template>
        <this.definition @name='n'>block</this.definition>
      </template>
    },
    setComponentTemplate(
      precompileTemplate('<this.definition @name="n">block</this.definition>', {
        strictMode: true,
      }),
      class extends Host {}
    ),
  ],
  [
    '{{#component this.definition}}',
    'block',
    class extends Host {
      <template>{{#component this.definition name='n'}}block{{/component}}</template>
    },
    setComponentTemplate(
      precompileTemplate('{{#component this.definition name="n"}}block{{/component}}', {
        strictMode: true,
      }),
      class extends Host {}
    ),
  ],
  [
    '<@definition />',
    'block',
    class extends Host {
      <template>
        <@definition @name='n'>block</@definition>
      </template>
    },
    setComponentTemplate(
      precompileTemplate('<@definition @name="n">block</@definition>', { strictMode: true }),
      class extends Host {}
    ),
  ],
  [
    'the value of a {{#let}}',
    'block',
    class extends Host {
      <template>
        {{#let this.definition as |Definition|}}<Definition @name='n'>block</Definition>{{/let}}
      </template>
    },
    setComponentTemplate(
      precompileTemplate(
        '{{#let this.definition as |Definition|}}<Definition @name="n">block</Definition>{{/let}}',
        { strictMode: true }
      ),
      class extends Host {}
    ),
  ],
];

module('A dynamic component invocation follows its value', function (hooks) {
  setupRenderingTest(hooks);

  hooks.beforeEach(function () {
    host = null;
    counts = {};
  });

  for (let [invocation, block, inTag, inString] of INVOCATIONS) {
    for (let [form, Shape] of [
      ['<template>', inTag],
      ['template string', inString],
    ]) {
      test(`${invocation}, ${form}`, async function (assert) {
        let state = new State();
        let text = () => this.element.textContent.replace(/\s+/g, '');
        let change = async (definition) => {
          host.definition = definition;
          state.definition = definition;
          await settled();
        };

        await render(
          <template>
            <Shape @definition={{state.definition}} @curried={{component Second extra='e'}} />
          </template>
        );
        assert.strictEqual(text(), `first(n)${block}`, 'a class with a class-body template');
        assert.deepEqual(counts, { 'created first': 1 }, 'its component is created');

        await change(Second);
        assert.strictEqual(text(), `second(n)${block}`, 'another class with a class-body template');
        assert.deepEqual(
          counts,
          { 'created first': 1, 'destroyed first': 1, 'created second': 1 },
          'the first is destroyed once, the second is created once'
        );

        await change(TemplateOnly);
        assert.strictEqual(text(), `only(n)${block}`, 'a template-only component');
        assert.deepEqual(
          counts,
          { 'created first': 1, 'destroyed first': 1, 'created second': 1, 'destroyed second': 1 },
          'the second is destroyed'
        );

        await change(Registered);
        assert.strictEqual(text(), `registered(n)${block}`, 'a class with a registered template');

        await change(host.args.curried);
        assert.strictEqual(text(), `second(ne)${block}`, 'a curried component');

        await change(null);
        assert.strictEqual(text(), '', 'null renders nothing');

        await change(First);
        assert.strictEqual(text(), `first(n)${block}`, 'a component after null');

        await change(undefined);
        assert.strictEqual(text(), '', 'undefined renders nothing');

        await change(First);
        assert.strictEqual(text(), `first(n)${block}`, 'a component after undefined');
        assert.deepEqual(
          counts,
          {
            'created first': 3,
            'destroyed first': 2,
            'created second': 2,
            'destroyed second': 2,
            'created registered': 1,
            'destroyed registered': 1,
          },
          'each component was created once per value and destroyed when it was replaced'
        );
      });
    }
  }
});
