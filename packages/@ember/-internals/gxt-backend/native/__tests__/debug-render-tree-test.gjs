// gxt NATIVE layer: `renderer:-dom`.debugRenderTree.capture() → gxt
// captureRenderTree over the owner's render roots, with component names from
// the native `resolveComponentName` host hook (not gxt's internal `NativeComponent`
// factory / template wrapper names).
import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { Input, setComponentTemplate } from '@ember/component';
import templateOnly from '@ember/component/template-only';
import { capabilities, on, setModifierManager } from '@ember/modifier';
import { run } from '@ember/runloop';
import { setupNativeRendering } from './-helpers';

const { module, test } = QUnit;

function names(nodes, out = []) {
  for (let node of nodes) {
    out.push(node.name);
    names(node.children, out);
  }
  return out;
}

module('gxt-native | debugRenderTree', function (hooks) {
  setupNativeRendering(hooks);

  test('capture() names Ember components by their definition', function (assert) {
    let InnerTemplateOnly = <template><i>{{@v}}</i></template>;
    let Badge = setComponentTemplate(<template><b>badge</b></template>, templateOnly('my-app/badge', 'Badge'));
    class OuterCard extends Component {
      <template><section><InnerTemplateOnly @v="1" /><Badge /></section></template>
    }
    this.render(OuterCard);

    let renderer = this.owner.lookup('renderer:-dom');
    let tree = renderer.debugRenderTree.capture();
    let all = names(tree);

    assert.strictEqual(tree.length, 1, 'one root for this owner');
    assert.strictEqual(tree[0].name, '{ROOT}', 'the renderComponent root is {ROOT} (Glimmer parity)');
    assert.ok(all.includes('InnerTemplateOnly'), `template-only gxt component named by its binding (${all.join(', ')})`);
    assert.ok(all.includes('Badge'), 'templateOnly() definition named by its definition name');
    assert.notOk(all.includes('NativeComponent'), 'never the native factory name');
    assert.strictEqual(tree[0].type, 'component');
    assert.ok(tree[0].bounds?.firstNode, 'bounds captured');
  });

  test('capture() lists element modifiers under the component rendering the element', function (assert) {
    // Glimmer (`ComponentElementOperations#addModifier`): a `modifier` node per
    // element modifier — name, arguments, the manager's debug instance (null
    // for `on`), the element as bounds — under the component rendering it,
    // even from inside a block.
    let instances = [];
    function tagged() {}
    setModifierManager(
      () => ({
        capabilities: capabilities('3.22'),
        createModifier() {
          let instance = { tagged: true };
          instances.push(instance);
          return instance;
        },
        installModifier() {},
        updateModifier() {},
        destroyModifier() {},
      }),
      tagged
    );
    let Leaf = <template><u>leaf</u></template>;
    let card;
    class Card extends Component {
      @tracked show = true;
      go = () => {};
      constructor(owner, args) {
        super(owner, args);
        card = this;
      }
      <template>
        <section><button {{on "click" this.go}}>go</button>{{#if this.show}}<i {{tagged "x" tone="red"}}>i</i><Leaf />{{/if}}</section>
      </template>
    }
    this.render(Card);
    let renderer = this.owner.lookup('renderer:-dom');
    let sectionEl = this.element.querySelector('section');
    let capture = () => renderer.debugRenderTree.capture()[0];

    let [onNode, taggedNode, leafNode] = capture().children;
    assert.strictEqual(onNode.type, 'modifier');
    assert.strictEqual(onNode.name, 'on');
    assert.strictEqual(onNode.instance, null, '`on` has no debug instance');
    assert.deepEqual(onNode.args.named, {});
    assert.strictEqual(onNode.args.positional[0], 'click');
    assert.strictEqual(onNode.args.positional[1], card.go);
    assert.strictEqual(onNode.bounds.parentElement, sectionEl);
    assert.strictEqual(onNode.bounds.firstNode, sectionEl.querySelector('button'));
    assert.strictEqual(onNode.bounds.lastNode, sectionEl.querySelector('button'));
    assert.deepEqual(onNode.children, []);

    // a modifier on an element inside `{{#if}}` (beside one component)
    assert.strictEqual(taggedNode.type, 'modifier');
    assert.strictEqual(taggedNode.name, 'tagged', 'a custom manager: the definition name');
    assert.strictEqual(taggedNode.instance, instances[0], 'a custom manager: its modifier');
    assert.deepEqual(taggedNode.args, { positional: ['x'], named: { tone: 'red' } });
    assert.strictEqual(taggedNode.bounds.firstNode, sectionEl.querySelector('i'));
    assert.strictEqual(leafNode.type, 'component');
    assert.strictEqual(leafNode.name, 'Leaf');

    // a removed element's modifier leaves the tree
    run(() => (card.show = false));
    let children = capture().children;
    assert.deepEqual(
      children.map((node) => node.name),
      ['on'],
      'only the button modifier is left'
    );
  });

  test('capture(): a modifier replaced on the same element leaves the tree', function (assert) {
    let manager = () => ({
      capabilities: capabilities('3.22'),
      createModifier() {
        return {};
      },
      installModifier() {},
      updateModifier() {},
      destroyModifier() {},
    });
    function first() {}
    function second() {}
    setModifierManager(manager, first);
    setModifierManager(manager, second);
    let probe;
    class Probe extends Component {
      @tracked current = first;
      constructor(owner, args) {
        super(owner, args);
        probe = this;
      }
      <template><b {{this.current "v"}}>b</b></template>
    }
    this.render(Probe);
    let renderer = this.owner.lookup('renderer:-dom');
    let modifierNames = () =>
      renderer.debugRenderTree
        .capture()[0]
        .children.filter((node) => node.type === 'modifier')
        .map((node) => node.name);
    assert.deepEqual(modifierNames(), ['first']);
    // a new definition re-creates the modifier on the same element
    run(() => (probe.current = second));
    assert.deepEqual(modifierNames(), ['second'], 'the replaced modifier is gone');
  });

  test('capture() is scoped to the renderer owner and drops destroyed roots', function (assert) {
    let Leaf = <template>leaf</template>;
    this.render(Leaf);
    let renderer = this.owner.lookup('renderer:-dom');
    assert.strictEqual(renderer.debugRenderTree.capture().length, 1);
    this.result.destroy();
    this.result = null;
    assert.strictEqual(renderer.debugRenderTree.capture().length, 0);
  });

  test('capture(): a node has one id while it is rendered, and no later node gets it', function (assert) {
    // Ember Inspector keeps the row of a node (its parent, whether it is
    // expanded) by the node's id, from one capture to the next. gxt hands the
    // id of a destroyed component to the next one it creates.
    let First = <template><i>first</i></template>;
    let Second = <template><b>second</b></template>;
    let card;
    class Card extends Component {
      @tracked first = true;
      constructor(owner, args) {
        super(owner, args);
        card = this;
      }
      <template>{{#if this.first}}<First />{{else}}<Second />{{/if}}</template>
    }
    this.render(Card);
    let renderer = this.owner.lookup('renderer:-dom');
    let capture = () => {
      let [root] = renderer.debugRenderTree.capture();
      let [child] = root.children;
      return { root: root.id, name: child.name, id: child.id };
    };

    let captured = [capture()];
    for (let i = 0; i < 4; i++) {
      run(() => (card.first = !card.first));
      captured.push(capture());
    }
    let ids = captured.map(({ id }) => id);

    assert.deepEqual(
      captured.map(({ name }) => name),
      ['First', 'Second', 'First', 'Second', 'First']
    );
    assert.strictEqual(
      new Set(ids).size,
      ids.length,
      `each component that replaced another has an id of its own (${ids.join(', ')})`
    );
    assert.strictEqual(
      new Set(captured.map(({ root }) => root)).size,
      1,
      'the component that stays has the same id in every capture'
    );
    assert.notOk(ids.includes(captured[0].root), 'which none of the others got');
    assert.strictEqual(capture().id, ids[4], 'a second capture gives a node the same id');
  });

  test('capture() lists a modifier where its element is among the components', function (assert) {
    // Glimmer lists a modifier where it renders the element: after the
    // components before the element, before the ones in it and after it.
    let Before = <template><i>before</i></template>;
    let Inside = <template><b>inside</b></template>;
    let After = <template><u>after</u></template>;
    class Card extends Component {
      go = () => {};
      <template>
        <section><Before /><button {{on "click" this.go}}><Inside /></button><After /></section>
      </template>
    }
    this.render(Card);
    let [root] = this.owner.lookup('renderer:-dom').debugRenderTree.capture();

    assert.deepEqual(
      root.children.map((node) => node.name),
      ['Before', 'on', 'Inside', 'After']
    );
  });

  test('a component names what gxt keeps on it, for Ember Inspector to leave out', function (assert) {
    // Ember Inspector lists the own properties of an object, but the ones
    // that the object's `_debugInfo()` names under `skipProperties`.
    let card;
    let own;
    class Own extends Component {
      constructor(owner, args) {
        super(owner, args);
        own = this;
      }
      _debugInfo() {
        return 'its own';
      }
      <template>own</template>
    }
    class Card extends Component {
      title = 'card';
      constructor(owner, args) {
        super(owner, args);
        card = this;
      }
      <template><p>{{this.title}}</p><Own /><Input @value="typed" /></template>
    }
    this.render(Card);
    let [root] = this.owner.lookup('renderer:-dom').debugRenderTree.capture();
    let input = root.children.find((node) => node.name === 'Input').instance;
    // `_debugInfo` is a name that the Inspector never lists.
    let listed = (object) => {
      let { skipProperties } = object._debugInfo().propertyInfo;
      return Object.getOwnPropertyNames(object).filter(
        (name) => name !== '_debugInfo' && !skipProperties.includes(name)
      );
    };

    assert.ok(Object.hasOwn(card, 'template'), 'the template of the component is on it');
    assert.deepEqual(listed(card).sort(), ['args', 'title'], 'a Glimmer component');
    assert.notOk(Object.keys(card).includes('_debugInfo'), 'which does not enumerate the method');
    assert.ok(Object.hasOwn(input, '_debug_args'), 'the arguments of an internal component are on it');
    assert.notOk(listed(input).includes('template'), 'an internal component: its template');
    assert.notOk(listed(input).includes('_debug_args'), 'an internal component: its arguments');
    assert.strictEqual(own._debugInfo(), 'its own', 'a `_debugInfo` of the class is kept');
  });
});
