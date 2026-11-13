import { AbstractStrictTestCase, buildOwner, moduleFor } from 'internal-test-helpers';
import type Owner from '@ember/owner';
import { trackedObject } from '@ember/reactive/collections';
import { renderComponent, renderSettled } from '@ember/renderer';
import { run } from '@ember/runloop';
import { precompileTemplate } from '@ember/template-compilation';
import templateOnly from '@ember/component/template-only';
import GlimmerComponent from '@glimmer/component';
import { associateDestroyableChild, registerDestructor } from '@glimmer/destroyable';
import { setComponentTemplate } from '@glimmer/manager';

// A `{{value}}` whose value is a component (a component class, a template-only
// component, a curried component) renders the component, invoked without
// arguments, wherever the mustache is content: at the top of a template, in a
// block, in a row, inside an element, as an argument, a property or a block
// parameter. A value that changes to another component, to text or to nothing
// destroys the component it rendered. As the value of an attribute a
// template-only component is text.

// What `parent` holds, without comment nodes, which each renderer keeps as
// its own markers.
function content(parent: Element): string {
  return parent.innerHTML.replace(/<!--[\s\S]*?-->/g, '');
}

interface State {
  value: unknown;
  open: boolean;
}

class ContentComponentTestCase extends AbstractStrictTestCase {
  owner: Owner;
  log: string[] = [];

  constructor(assert: QUnit['assert']) {
    super(assert);
    this.owner = buildOwner({});
    associateDestroyableChild(this, this.owner);
  }

  // A component class that renders `<b>{{@text}}hello</b>` and logs its life.
  hello(): object {
    let log = this.log;
    class Hello extends GlimmerComponent {
      constructor(owner: Owner, args: object) {
        super(owner, args);
        log.push('hello created');
      }
      willDestroy(): void {
        super.willDestroy();
        log.push('hello destroyed');
      }
    }
    return setComponentTemplate(precompileTemplate('<b>{{@text}}hello</b>'), Hello);
  }

  // A template-only component.
  plain(): object {
    return setComponentTemplate(precompileTemplate('<i>plain</i>'), templateOnly());
  }

  render(component: object): Element {
    let into = document.createElement('div');
    document.querySelector('#qunit-fixture')!.append(into);
    let result = renderComponent(component, { owner: this.owner, into });
    registerDestructor(this, () => result.destroy());
    return into;
  }

  async change(change: () => void): Promise<void> {
    run(change);
    await renderSettled();
  }

  // A state whose value is the component class of `hello()`.
  state(): State {
    return trackedObject<State>({ value: this.hello(), open: true });
  }

  // Renders `Root`, whose template reads `state.value` as content, and checks
  // each kind of value: the component class, text, nothing, a template-only
  // component, and the class again. `around` wraps the expected content in
  // what the template has around it, and `places` is how many mustaches of
  // the template render the value: each has a component of its own.
  async assertComponentContent(
    Root: object,
    state: State,
    around: (content: string) => string = (content) => content,
    places = 1
  ): Promise<void> {
    let assert = this.assert;
    let Hello = state.value;
    let Plain = this.plain();
    let each = (...entries: string[]) =>
      entries.flatMap((entry) => new Array<string>(places).fill(entry));

    let element = this.render(Root);
    assert.strictEqual(content(element), around('<b>hello</b>'), 'a component class');
    assert.deepEqual(this.log, each('hello created'), 'created once');

    await this.change(() => (state.value = 'some <text>'));
    assert.strictEqual(content(element), around('some &lt;text&gt;'), 'text');
    assert.deepEqual(
      this.log,
      each('hello created', 'hello destroyed'),
      'the component is destroyed'
    );

    await this.change(() => (state.value = null));
    assert.strictEqual(content(element), around(''), 'nothing');

    await this.change(() => (state.value = Plain));
    assert.strictEqual(content(element), around('<i>plain</i>'), 'a template-only component');

    await this.change(() => (state.value = Hello));
    assert.strictEqual(content(element), around('<b>hello</b>'), 'the component class again');
    assert.deepEqual(
      this.log,
      each('hello created', 'hello destroyed', 'hello created'),
      'created again'
    );

    await this.change(() => (state.value = undefined));
    assert.strictEqual(content(element), around(''), 'nothing again');
    assert.deepEqual(
      this.log,
      each('hello created', 'hello destroyed', 'hello created', 'hello destroyed'),
      'destroyed again'
    );
  }
}

moduleFor(
  'Content: a component as the value of a mustache',
  class extends ContentComponentTestCase {
    async ['@test at the top of a template']() {
      let state = this.state();
      let Root = setComponentTemplate(
        precompileTemplate('{{state.value}}', {
          strictMode: true,
          scope: () => ({ state }),
        }),
        templateOnly()
      );
      await this.assertComponentContent(Root, state);
    }

    async ['@test between text and elements']() {
      let state = this.state();
      let Root = setComponentTemplate(
        precompileTemplate('before{{state.value}}<u>after</u>', {
          strictMode: true,
          scope: () => ({ state }),
        }),
        templateOnly()
      );
      await this.assertComponentContent(Root, state, (content) => `before${content}<u>after</u>`);
    }

    async ['@test in an {{#if}}']() {
      let state = this.state();
      let Root = setComponentTemplate(
        precompileTemplate('{{#if state.open}}{{state.value}}{{/if}}', {
          strictMode: true,
          scope: () => ({ state }),
        }),
        templateOnly()
      );
      await this.assertComponentContent(Root, state);
    }

    async ['@test in an {{#if}}, between text and elements']() {
      let state = this.state();
      let Root = setComponentTemplate(
        precompileTemplate('{{#if state.open}}before{{state.value}}<u>after</u>{{/if}}', {
          strictMode: true,
          scope: () => ({ state }),
        }),
        templateOnly()
      );
      await this.assertComponentContent(Root, state, (content) => `before${content}<u>after</u>`);
    }

    async ['@test in the rows of an {{#each}}']() {
      let rows = ['a', 'b'];
      let state = this.state();
      let Root = setComponentTemplate(
        precompileTemplate('{{#each rows as |row|}}{{row}}:{{state.value}};{{/each}}', {
          strictMode: true,
          scope: () => ({ state, rows }),
        }),
        templateOnly()
      );
      await this.assertComponentContent(Root, state, (content) => `a:${content};b:${content};`, 2);
    }

    async ['@test inside an element']() {
      let state = this.state();
      let Root = setComponentTemplate(
        precompileTemplate('<p>{{state.value}}</p>', {
          strictMode: true,
          scope: () => ({ state }),
        }),
        templateOnly()
      );
      await this.assertComponentContent(Root, state, (content) => `<p>${content}</p>`);
    }

    async ['@test as an argument']() {
      let Child = setComponentTemplate(
        precompileTemplate('{{@value}}', { strictMode: true }),
        templateOnly()
      );
      let state = this.state();
      let Root = setComponentTemplate(
        precompileTemplate('<Child @value={{state.value}} />', {
          strictMode: true,
          scope: () => ({ state, Child }),
        }),
        templateOnly()
      );
      await this.assertComponentContent(Root, state);
    }

    async ['@test as an argument, in an {{#if}}']() {
      let Child = setComponentTemplate(
        precompileTemplate('{{#if @open}}<p>{{@value}}</p>{{@value}}{{/if}}', { strictMode: true }),
        templateOnly()
      );
      let Hello = this.hello();
      let state = trackedObject<State>({ value: Hello, open: false });
      let Root = setComponentTemplate(
        precompileTemplate('<Child @value={{state.value}} @open={{state.open}} />', {
          strictMode: true,
          scope: () => ({ state, Child }),
        }),
        templateOnly()
      );

      let element = this.render(Root);
      this.assert.strictEqual(content(element), '', 'closed');
      this.assert.deepEqual(this.log, [], 'nothing is created');

      await this.change(() => (state.open = true));
      this.assert.strictEqual(content(element), '<p><b>hello</b></p><b>hello</b>', 'open');
      this.assert.deepEqual(this.log, ['hello created', 'hello created']);

      await this.change(() => (state.open = false));
      this.assert.strictEqual(content(element), '', 'closed again');
      this.assert.deepEqual(
        this.log,
        ['hello created', 'hello created', 'hello destroyed', 'hello destroyed'],
        'the components leave with the block'
      );
    }

    async ['@test as a property of a component']() {
      class Holder extends GlimmerComponent<{ Args: { state: State } }> {
        get value(): unknown {
          return this.args.state.value;
        }
      }
      setComponentTemplate(
        precompileTemplate('{{this.value}}{{#if @state.open}}[{{this.value}}]{{/if}}', {
          strictMode: true,
        }),
        Holder
      );
      let state = this.state();
      let Root = setComponentTemplate(
        precompileTemplate('<Holder @state={{state}} />', {
          strictMode: true,
          scope: () => ({ state, Holder }),
        }),
        templateOnly()
      );
      await this.assertComponentContent(Root, state, (content) => `${content}[${content}]`, 2);
    }

    async ['@test as a block parameter']() {
      let Provider = setComponentTemplate(
        precompileTemplate('{{yield @value}}', { strictMode: true }),
        templateOnly()
      );
      let state = this.state();
      let Root = setComponentTemplate(
        precompileTemplate('<Provider @value={{state.value}} as |value|>{{value}}</Provider>', {
          strictMode: true,
          scope: () => ({ state, Provider }),
        }),
        templateOnly()
      );
      await this.assertComponentContent(Root, state);
    }

    async ['@test as the value of a {{#let}}']() {
      let state = this.state();
      let Root = setComponentTemplate(
        precompileTemplate('{{#let state.value as |value|}}{{value}}{{/let}}', {
          strictMode: true,
          scope: () => ({ state }),
        }),
        templateOnly()
      );
      await this.assertComponentContent(Root, state);
    }

    async ['@test a curried component as a block parameter']() {
      let Hello = this.hello();
      let state = trackedObject({ text: 'one ', open: false });
      let Provider = setComponentTemplate(
        precompileTemplate('{{yield (component Hello text=@text)}}', {
          strictMode: true,
          scope: () => ({ Hello }),
        }),
        templateOnly()
      );
      let Root = setComponentTemplate(
        precompileTemplate(
          '<Provider @text={{state.text}} as |item|>{{item}}{{#if state.open}}[{{item}}]{{/if}}</Provider>',
          { strictMode: true, scope: () => ({ state, Provider }) }
        ),
        templateOnly()
      );

      let element = this.render(Root);
      this.assert.strictEqual(content(element), '<b>one hello</b>', 'the block');
      this.assert.deepEqual(this.log, ['hello created']);

      await this.change(() => (state.open = true));
      this.assert.strictEqual(content(element), '<b>one hello</b>[<b>one hello</b>]', 'open');
      this.assert.deepEqual(this.log, ['hello created', 'hello created']);

      await this.change(() => (state.text = 'two '));
      this.assert.strictEqual(
        content(element),
        '<b>two hello</b>[<b>two hello</b>]',
        'its argument'
      );
      this.assert.strictEqual(this.log.length, 2, 'the components stay');

      await this.change(() => (state.open = false));
      this.assert.strictEqual(content(element), '<b>two hello</b>', 'closed');
      this.assert.deepEqual(this.log, ['hello created', 'hello created', 'hello destroyed']);
    }

    async ['@test a curried component']() {
      let Hello = this.hello();
      let Plain = this.plain();
      let state = trackedObject({ text: 'one ', curried: true, open: true });
      let Child = setComponentTemplate(
        precompileTemplate('{{#if @open}}<p>{{@value}}</p>[{{@value}}]{{/if}}', {
          strictMode: true,
        }),
        templateOnly()
      );
      let Root = setComponentTemplate(
        precompileTemplate(
          '<Child @value={{if state.curried (component Hello text=state.text) Plain}} @open={{state.open}} />',
          { strictMode: true, scope: () => ({ state, Child, Hello, Plain }) }
        ),
        templateOnly()
      );

      let element = this.render(Root);
      let one = '<b>one hello</b>';
      this.assert.strictEqual(content(element), `<p>${one}</p>[${one}]`, 'curried');
      this.assert.deepEqual(this.log, ['hello created', 'hello created']);

      await this.change(() => (state.text = 'two '));
      let two = '<b>two hello</b>';
      this.assert.strictEqual(content(element), `<p>${two}</p>[${two}]`, 'its argument');
      this.assert.strictEqual(this.log.length, 2, 'the components stay');

      await this.change(() => (state.curried = false));
      let plain = '<i>plain</i>';
      this.assert.strictEqual(content(element), `<p>${plain}</p>[${plain}]`, 'another');
      this.assert.deepEqual(
        this.log.slice(2),
        ['hello destroyed', 'hello destroyed'],
        'the curried components are destroyed'
      );

      await this.change(() => (state.curried = true));
      this.assert.strictEqual(content(element), `<p>${two}</p>[${two}]`, 'curried again');
    }

    async ['@test a curried component at the top of a template that other values replace']() {
      let Hello = this.hello();
      let Plain = this.plain();
      let state = trackedObject({ text: 'one ', curried: true, other: Plain as unknown });
      let Child = setComponentTemplate(
        precompileTemplate('{{@value}}', { strictMode: true }),
        templateOnly()
      );
      let Root = setComponentTemplate(
        precompileTemplate(
          '<Child @value={{if state.curried (component Hello text=state.text) state.other}} />',
          { strictMode: true, scope: () => ({ state, Child, Hello }) }
        ),
        templateOnly()
      );

      let element = this.render(Root);
      this.assert.strictEqual(content(element), '<b>one hello</b>', 'curried');
      this.assert.deepEqual(this.log, ['hello created']);

      await this.change(() => (state.text = 'two '));
      this.assert.strictEqual(content(element), '<b>two hello</b>', 'its argument');
      this.assert.strictEqual(this.log.length, 1, 'the component stays');

      await this.change(() => (state.curried = false));
      this.assert.strictEqual(content(element), '<i>plain</i>', 'a template-only component');
      this.assert.deepEqual(this.log, ['hello created', 'hello destroyed'], 'destroyed');

      await this.change(() => (state.other = Hello));
      this.assert.strictEqual(content(element), '<b>hello</b>', 'a component class');
      this.assert.deepEqual(this.log, ['hello created', 'hello destroyed', 'hello created']);

      await this.change(() => (state.other = 'some <text>'));
      this.assert.strictEqual(content(element), 'some &lt;text&gt;', 'text');
      this.assert.deepEqual(this.log.slice(3), ['hello destroyed'], 'the class is destroyed');

      await this.change(() => (state.other = null));
      this.assert.strictEqual(content(element), '', 'nothing');

      await this.change(() => (state.other = Plain));
      this.assert.strictEqual(content(element), '<i>plain</i>', 'the template-only one again');

      await this.change(() => (state.curried = true));
      this.assert.strictEqual(content(element), '<b>two hello</b>', 'curried again');
      this.assert.deepEqual(this.log.slice(4), ['hello created'], 'created again');
    }

    async ['@test as the value of an attribute a template-only component is text']() {
      let Plain = this.plain();
      let state = trackedObject<State>({ value: Plain, open: true });
      let Root = setComponentTemplate(
        precompileTemplate(
          '<p title={{state.value}} data-value="{{state.value}}!"></p>{{#if state.open}}<u title={{state.value}}></u>{{/if}}',
          { strictMode: true, scope: () => ({ state }) }
        ),
        templateOnly()
      );

      let element = this.render(Root);
      let p = element.querySelector('p')!;
      let u = element.querySelector('u')!;
      this.assert.strictEqual(p.getAttribute('title'), String(Plain), 'the attribute');
      this.assert.strictEqual(p.getAttribute('data-value'), `${String(Plain)}!`, 'in a string');
      this.assert.strictEqual(u.getAttribute('title'), String(Plain), 'in a block');
      this.assert.strictEqual(element.querySelectorAll('i').length, 0, 'nothing is rendered');
    }
  }
);
