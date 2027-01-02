import { moduleFor, RenderingTestCase, strip, equalTokens } from 'internal-test-helpers';

import { tracked } from '@glimmer/tracking';
import { settled } from '@ember/test-helpers';
import { precompileTemplate } from '@ember/template-compilation';
import { setComponentTemplate } from '@glimmer/manager';

import Component from '@glimmer/component';

const COMMENT_NODE = 8;

class State {
  @tracked text;
  @tracked showModal = false;

  constructor(text) {
    this.text = text;
  }
}

moduleFor(
  '{{in-element}}',
  class extends RenderingTestCase {
    async ['@test allows rendering into an external element']() {
      let someElement = document.createElement('div');
      let state = new State('Whoop!');

      this.render(
        strip`
          {{#in-element this.someElement}}
            {{this.state.text}}
          {{/in-element}}
        `,
        {
          someElement,
          state,
        }
      );

      equalTokens(this.element, '<!---->');
      equalTokens(someElement, 'Whoop!');

      this.assertStableRerender();

      state.text = 'Huzzah!!';
      await settled();

      equalTokens(this.element, '<!---->');
      equalTokens(someElement, 'Huzzah!!');

      state.text = 'Whoop!';
      await settled();

      equalTokens(this.element, '<!---->');
      equalTokens(someElement, 'Whoop!');
    }

    async ["@test it replaces the external element's content by default"]() {
      let someElement = document.createElement('div');
      someElement.appendChild(document.createTextNode('foo '));
      let state = new State('bar');

      this.render(
        strip`
          {{#in-element this.someElement insertBefore=undefined}}
            {{this.state.text}}
          {{/in-element}}
        `,
        {
          someElement,
          state,
        }
      );

      equalTokens(this.element, '<!---->');
      equalTokens(someElement, 'bar');

      this.assertStableRerender();

      state.text = 'bar!!';
      await settled();

      equalTokens(this.element, '<!---->');
      equalTokens(someElement, 'bar!!');

      state.text = 'bar';
      await settled();

      equalTokens(this.element, '<!---->');
      equalTokens(someElement, 'bar');
    }

    async ['@test allows appending to the external element with insertBefore=null']() {
      let someElement = document.createElement('div');
      someElement.appendChild(document.createTextNode('foo '));
      let state = new State('bar');

      this.render(
        strip`
          {{#in-element this.someElement insertBefore=null}}
            {{this.state.text}}
          {{/in-element}}
        `,
        {
          someElement,
          state,
        }
      );

      equalTokens(this.element, '<!---->');
      equalTokens(someElement, 'foo bar');

      this.assertStableRerender();

      state.text = 'bar!!';
      await settled();

      equalTokens(this.element, '<!---->');
      equalTokens(someElement, 'foo bar!!');

      state.text = 'bar';
      await settled();

      equalTokens(this.element, '<!---->');
      equalTokens(someElement, 'foo bar');
    }

    ['@test does not allow insertBefore=non-null-value']() {
      let someElement = document.createElement('div');

      expectAssertion(() => {
        this.render(
          strip`
            {{#in-element this.someElement insertBefore=".foo"}}
              {{this.text}}
            {{/in-element}}
          `,
          {
            someElement,
            text: 'Whoop!',
          }
        );
      }, /Can only pass null to insertBefore in in-element, received:/);
    }

    ['@test does not allow null as a destination element']() {
      let someElement = null;

      expectAssertion(() => {
        this.render(
          strip`
            {{#in-element this.someElement}}
              {{this.text}}
            {{/in-element}}
          `,
          {
            someElement,
            text: 'Whoop!',
          }
        );
      }, /You cannot pass a null or undefined destination element to in-element/);
    }

    ['@test does not undefined as a destination element']() {
      let someElement = undefined;

      expectAssertion(() => {
        this.render(
          strip`
            {{#in-element this.someElement}}
              {{this.text}}
            {{/in-element}}
          `,
          {
            someElement,
            text: 'Whoop!',
          }
        );
      }, /You cannot pass a null or undefined destination element to in-element/);
    }

    async ['@test components are cleaned up properly'](assert) {
      let hooks = [];

      let someElement = document.createElement('div');

      this.owner.register(
        'component:modal-display',
        setComponentTemplate(
          precompileTemplate(`{{@text}}`),
          class extends Component {
            constructor(owner, args) {
              super(owner, args);
              hooks.push('constructor');
            }

            willDestroy() {
              super.willDestroy();
              hooks.push('willDestroy');
            }
          }
        )
      );
      let state = new State('Whoop!');

      this.render(
        strip`
          {{#if this.state.showModal}}
            {{#in-element this.someElement}}
              {{modal-display text=this.state.text}}
            {{/in-element}}
          {{/if}}
        `,
        {
          someElement,
          state,
        }
      );

      equalTokens(this.element, '<!---->');
      equalTokens(someElement, '');

      this.assertStableRerender();

      state.showModal = true;
      await settled();

      equalTokens(this.element, '<!---->');
      equalTokens(someElement, 'Whoop!');

      state.text = 'Huzzah!';
      await settled();

      equalTokens(this.element, '<!---->');
      equalTokens(someElement, 'Huzzah!');

      state.text = 'Whoop!';
      await settled();

      equalTokens(this.element, '<!---->');
      equalTokens(someElement, 'Whoop!');

      state.showModal = false;
      await settled();

      equalTokens(this.element, '<!---->');
      equalTokens(someElement, '');

      assert.deepEqual(hooks, ['constructor', 'willDestroy']);
    }

    async ['@test appending to the root element should not cause double clearing']() {
      let state = new State('Whoop!');

      this.render(
        strip`
          Before
          {{#in-element this.rootElement insertBefore=null}}
            {{this.state.text}}
          {{/in-element}}
          After
        `,
        {
          rootElement: this.element,
          state,
        }
      );

      equalTokens(this.element, 'BeforeWhoop!<!---->After');

      this.assertStableRerender();

      state.text = 'Huzzah!';
      await settled();

      equalTokens(this.element, 'BeforeHuzzah!<!---->After');

      // teardown happens in afterEach and should not cause double-clearing error
    }

    ['@test the block leaves an empty comment where it is written, in the template of a component too'](
      assert
    ) {
      let outside = document.createElement('div');
      this.owner.register(
        'component:only-block',
        setComponentTemplate(
          precompileTemplate('{{#in-element @to}}outside{{/in-element}}'),
          class extends Component {}
        )
      );
      // Its destination is an element the same render creates.
      this.owner.register(
        'component:between-text',
        setComponentTemplate(
          precompileTemplate('before{{#in-element this.destination}}inside{{/in-element}}after'),
          class extends Component {
            get destination() {
              return document.getElementById('in-element-of-the-same-render');
            }
          }
        )
      );

      this.render(
        '<p></p><OnlyBlock @to={{this.outside}} /><div id="in-element-of-the-same-render"></div><BetweenText />',
        { outside }
      );

      let comments = (html) => html.replace(/<!--[\s\S]*?-->/g, '<!---->');
      let paragraph = this.element.querySelector('p');
      let destination = this.element.querySelector('div');
      assert.strictEqual(outside.textContent, 'outside', 'the block is in its destination');
      assert.strictEqual(destination.textContent, 'inside', 'and in the one of the same render');
      assert.strictEqual(
        paragraph.nextSibling.nodeType,
        COMMENT_NODE,
        'a comment is all of the component that is only the block'
      );
      assert.true(
        /^(<!---->)+<div/.test(comments(this.element.innerHTML).slice('<p></p>'.length)),
        'and nothing else'
      );
      assert.true(
        /<\/div>before(<!---->)+after$/.test(comments(this.element.innerHTML)),
        'a comment stands between the text around the block'
      );
    }
  }
);
