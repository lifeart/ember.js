// gxt NATIVE layer: the namespace of an element whose parent element is
// outside its template. The parent decides it, as the HTML parser does: SVG in
// an `<svg>`, MathML in a `<math>`, HTML again in a `<foreignObject>`. That
// parent is an element of the template that invokes the component, the target
// of the render (`renderComponent({ into })`) or the destination of an
// `{{#in-element}}`.
import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { renderComponent } from '@ember/renderer';
import { run } from '@ember/runloop';
import { setupNativeRendering } from './-helpers';

const { module, test } = QUnit;
const HTML = 'http://www.w3.org/1999/xhtml';
const SVG = 'http://www.w3.org/2000/svg';
const NAMES = { [HTML]: 'html', [SVG]: 'svg' };

class State {
  @tracked show = false;
  @tracked label = 'one';
}

// `localName namespace` of every element in `root`, in document order.
function namespaces(root) {
  return [...root.querySelectorAll('*')].map(
    (element) => `${element.localName} ${NAMES[element.namespaceURI]}`
  );
}

module('gxt-native | the namespace an element takes from its parent', function (hooks) {
  setupNativeRendering(hooks);

  hooks.beforeEach(function () {
    this.results = [];
    // A new element in the fixture.
    this.target = (namespace, name) =>
      this.element.appendChild(document.createElementNS(namespace, name));
    this.renderInto = (into, component) => {
      run(() => {
        this.results.push(renderComponent(component, { owner: this.owner, into }));
      });
    };
  });

  hooks.afterEach(function () {
    run(() => this.results.forEach((result) => result.destroy()));
  });

  test('a root in a <foreignObject> creates HTML elements', function (assert) {
    let state = new State();
    let foreignObject = this.target(SVG, 'svg').appendChild(
      document.createElementNS(SVG, 'foreignObject')
    );
    this.renderInto(
      foreignObject,
      <template>
        <div></div>{{#if state.show}}<p></p>{{/if}}
      </template>
    );
    assert.deepEqual(namespaces(foreignObject), ['div html']);

    run(() => (state.show = true));
    assert.deepEqual(namespaces(foreignObject), ['div html', 'p html']);
  });

  test('{{#in-element}} into a <foreignObject> creates HTML elements', function (assert) {
    let state = new State();
    let host = this.target(HTML, 'div');
    let foreignObject = this.target(SVG, 'svg').appendChild(
      document.createElementNS(SVG, 'foreignObject')
    );
    this.renderInto(
      host,
      <template>
        {{#in-element foreignObject}}
          <div></div>{{#if state.show}}<p></p>{{/if}}
        {{/in-element}}
      </template>
    );
    assert.deepEqual(namespaces(foreignObject), ['div html']);

    run(() => (state.show = true));
    assert.deepEqual(namespaces(foreignObject), ['div html', 'p html']);
  });

  test('a component inside an <svg> of the template that invokes it creates SVG elements', function (assert) {
    let state = new State();
    let host = this.target(HTML, 'div');
    class Shape extends Component {
      <template><ellipse class={{state.label}} />{{#if state.show}}<line />{{/if}}</template>
    }
    let Dot = <template><circle />{{#if state.show}}<rect />{{/if}}</template>;
    let Group = <template>
      <g><Dot /></g>{{yield}}
    </template>;
    this.renderInto(
      host,
      <template>
        <svg><Group><Shape /></Group></svg>
      </template>
    );
    assert.deepEqual(namespaces(host), ['svg svg', 'g svg', 'circle svg', 'ellipse svg']);

    run(() => {
      state.show = true;
      state.label = 'two';
    });
    assert.deepEqual(namespaces(host), [
      'svg svg',
      'g svg',
      'circle svg',
      'rect svg',
      'ellipse svg',
      'line svg',
    ]);
    assert.strictEqual(host.querySelector('ellipse').getAttribute('class'), 'two');
  });

  test('a component inside a <foreignObject> of the template that invokes it creates HTML elements', function (assert) {
    let state = new State();
    let host = this.target(HTML, 'div');
    let Label = <template>
      <span></span>{{#if state.show}}<a></a>{{/if}}
    </template>;
    this.renderInto(
      host,
      <template>
        <svg><foreignObject><Label /></foreignObject></svg>
      </template>
    );
    assert.deepEqual(namespaces(host), ['svg svg', 'foreignObject svg', 'span html']);

    run(() => (state.show = true));
    assert.deepEqual(namespaces(host), ['svg svg', 'foreignObject svg', 'span html', 'a html']);
  });

  test('an <svg> of one root keeps its namespace when another root is rendered after it', function (assert) {
    let state = new State();
    let first = this.target(HTML, 'div');
    let second = this.target(HTML, 'div');
    let Dot = <template>{{#if state.show}}<circle />{{/if}}</template>;
    this.renderInto(
      first,
      <template>
        <svg>{{#if state.show}}<rect />{{/if}}<Dot /></svg>
      </template>
    );
    this.renderInto(
      second,
      <template>
        <p></p>
      </template>
    );
    assert.deepEqual(namespaces(first), ['svg svg']);

    run(() => (state.show = true));
    assert.deepEqual(namespaces(first), ['svg svg', 'rect svg', 'circle svg']);
  });
});
