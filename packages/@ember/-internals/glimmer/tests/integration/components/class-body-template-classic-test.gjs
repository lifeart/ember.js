// A classic component (`@ember/component`) whose template is a class-body
// `<template>`: the component renders its element (its `tagName`, its class
// names and its attribute bindings, with the attributes of the invocation)
// and the template in it, with the component as `this`, the arguments of the
// invocation and its block. The template follows the component's properties,
// changed with `set()`, and its arguments, and tells what blocks the
// invocation has; a component without an element renders the template alone.
// The component is invoked from a `<template>` and by name, and a subclass
// inherits the template. A class without any template renders its element
// and the block.
import { DEPRECATIONS } from '@ember/-internals/deprecations';
import { set } from '@ember/object';
import { tracked } from '@glimmer/tracking';
import {
  RenderingTestCase,
  expectClassicComponentDeprecation,
  moduleFor,
  runTask,
  testUnless,
} from 'internal-test-helpers';

import { Component } from '../../utils/helpers';

// Neither a build with the UNSTABLE_EMBER_DROP_CLASSIC_FEATURES flag nor one
// with the classic `Component` removed has classic components.
const NO_CLASSIC_COMPONENT =
  DEPRECATIONS.DEPRECATE_EMBER_COMPONENT.isRemoved ||
  Boolean(import.meta.env?.UNSTABLE_EMBER_DROP_CLASSIC_FEATURES);

class State {
  @tracked name = 'n';
  @tracked show = true;
}

moduleFor(
  'Components test: a class-body <template> of a classic component',
  class extends RenderingTestCase {
    // The element the invocation of the test marks with `data-test`.
    get marked() {
      return this.element.querySelector('[data-test]');
    }

    // What the render, or `element`, shows, without the whitespace of the
    // test's templates.
    shown(element = this.element) {
      return element.textContent.replace(/\s+/g, '');
    }

    [`${testUnless(NO_CLASSIC_COMPONENT)} it renders in the component's element and follows the component`](
      assert
    ) {
      expectClassicComponentDeprecation();
      let state = new State();
      let instance = null;
      let events = [];

      class Greeting extends Component {
        title = 'T';

        init() {
          super.init(...arguments);
          instance = this;
        }

        didInsertElement() {
          super.didInsertElement(...arguments);
          events.push('didInsertElement');
        }

        <template>greeting({{@name}}{{this.name}}{{this.title}}){{yield this.title}}</template>
      }

      this.owner.register(
        'component:x-outer',
        <template>
          {{#if state.show}}
            <Greeting
              @name={{state.name}}
              class='extra'
              data-test
              as |title|
            >block({{title}})</Greeting>
          {{/if}}
        </template>
      );
      this.render('<XOuter />');

      let element = this.marked;
      assert.strictEqual(element.tagName, 'DIV', 'the component has its element');
      assert.true(element.classList.contains('ember-view'), 'with the class of a view');
      assert.true(element.classList.contains('extra'), 'and the class of the invocation');
      assert.strictEqual(instance.element, element, 'which is the `element` of the component');
      assert.strictEqual(
        this.shown(element),
        'greeting(nnT)block(T)',
        'the template renders in it with the argument, the properties and the block'
      );
      assert.deepEqual(events, ['didInsertElement'], 'the component is inserted');

      runTask(() => set(instance, 'title', 'U'));
      assert.strictEqual(this.shown(element), 'greeting(nnU)block(U)', 'a property changes');

      runTask(() => (state.name = 'm'));
      assert.strictEqual(this.shown(element), 'greeting(mmU)block(U)', 'the argument changes');
      assert.strictEqual(this.marked, element, 'in the same element');

      runTask(() => (state.show = false));
      assert.strictEqual(this.shown(), '', 'the component is removed');
    }

    [`${testUnless(NO_CLASSIC_COMPONENT)} the element has the component's tag name, class names and attribute bindings`](
      assert
    ) {
      expectClassicComponentDeprecation();
      let instance = null;

      class Panel extends Component {
        tagName = 'section';
        classNames = ['box'];
        classNameBindings = ['active'];
        attributeBindings = ['title'];
        active = true;
        title = 'T';

        init() {
          super.init(...arguments);
          instance = this;
        }

        <template>panel({{this.title}}){{yield}}</template>
      }

      this.owner.register(
        'component:x-outer',
        <template>
          <Panel data-test>block</Panel>
        </template>
      );
      this.render('<XOuter />');

      let element = this.marked;
      assert.strictEqual(element.tagName, 'SECTION');
      for (let name of ['box', 'active', 'ember-view']) {
        assert.true(element.classList.contains(name), `the class ${name}`);
      }
      assert.strictEqual(element.getAttribute('title'), 'T');
      assert.strictEqual(this.shown(element), 'panel(T)block');

      runTask(() => set(instance, 'title', 'U'));
      assert.strictEqual(element.getAttribute('title'), 'U', 'the attribute binding changes');
      assert.strictEqual(this.shown(element), 'panel(U)block', 'and the template');
    }

    [`${testUnless(NO_CLASSIC_COMPONENT)} a component without an element renders the template alone`](
      assert
    ) {
      expectClassicComponentDeprecation();
      let state = new State();
      let instance = null;

      class Tagless extends Component {
        tagName = '';
        title = 'T';

        init() {
          super.init(...arguments);
          instance = this;
        }

        <template>tagless({{@name}}{{this.title}}){{yield}}</template>
      }

      this.owner.register(
        'component:x-outer',
        <template>
          <Tagless @name={{state.name}}>block</Tagless>
        </template>
      );
      this.render('<XOuter />');

      assert.strictEqual(this.shown(), 'tagless(nT)block');
      assert.strictEqual(this.element.children.length, 0, 'there is no element');

      runTask(() => set(instance, 'title', 'U'));
      assert.strictEqual(this.shown(), 'tagless(nU)block');

      runTask(() => (state.name = 'm'));
      assert.strictEqual(this.shown(), 'tagless(mU)block');
    }

    [`${testUnless(NO_CLASSIC_COMPONENT)} a subclass inherits the template`](assert) {
      expectClassicComponentDeprecation();

      class Base extends Component {
        title = 'base';

        <template>{{this.title}}({{@name}}){{yield}}</template>
      }

      class Derived extends Base {
        title = 'derived';
      }

      this.owner.register(
        'component:x-outer',
        <template>
          <Derived @name='n' data-test>block</Derived>
        </template>
      );
      this.render('<XOuter />');

      assert.strictEqual(this.marked.tagName, 'DIV');
      assert.strictEqual(this.shown(this.marked), 'derived(n)block');
    }

    [`${testUnless(NO_CLASSIC_COMPONENT)} the template tells what blocks the invocation has, and renders its own`](
      assert
    ) {
      expectClassicComponentDeprecation();
      let instance = null;

      class Blocks extends Component {
        init() {
          super.init(...arguments);
          instance = this;
        }

        <template>
          {{if (has-block) 'block' 'none'}}/{{if (has-block-params) 'params' 'none'}}:{{yield
            'p'
          }}|{{#if this.title}}yes{{else}}no{{/if}}
        </template>
      }

      this.owner.register(
        'component:x-outer',
        <template>
          <Blocks data-test as |value|>block({{value}})</Blocks>
        </template>
      );
      this.render('<XOuter />');

      assert.strictEqual(this.shown(this.marked), 'block/params:block(p)|no');

      runTask(() => set(instance, 'title', 'T'));
      assert.strictEqual(this.shown(this.marked), 'block/params:block(p)|yes');
    }

    [`${testUnless(NO_CLASSIC_COMPONENT)} a class without a template renders its element and the block`](
      assert
    ) {
      expectClassicComponentDeprecation();

      class Bare extends Component {
        tagName = 'span';
      }

      this.owner.register(
        'component:x-outer',
        <template>
          <Bare class='extra' data-test>block</Bare>
        </template>
      );
      this.render('<XOuter />');

      let element = this.marked;
      assert.strictEqual(element.tagName, 'SPAN');
      assert.true(element.classList.contains('ember-view'));
      assert.true(element.classList.contains('extra'));
      assert.strictEqual(this.shown(element), 'block');
    }

    [`${testUnless(NO_CLASSIC_COMPONENT)} it renders when the component is invoked by name`](
      assert
    ) {
      expectClassicComponentDeprecation();
      let instance = null;

      class Greeting extends Component {
        title = 'T';

        init() {
          super.init(...arguments);
          instance = this;
        }

        <template>greeting({{@name}}{{this.title}}){{yield}}</template>
      }

      this.owner.register('component:x-greeting', Greeting);
      this.render(
        '<XGreeting @name="n" class="extra" data-test>block</XGreeting>|{{#x-greeting name="c"}}curly{{/x-greeting}}'
      );

      let element = this.marked;
      assert.strictEqual(element.tagName, 'DIV');
      assert.true(element.classList.contains('extra'));
      assert.strictEqual(this.shown(), 'greeting(nT)block|greeting(cT)curly');

      runTask(() => set(instance, 'title', 'U'));
      assert.strictEqual(this.shown(), 'greeting(nT)block|greeting(cU)curly');
    }
  }
);
