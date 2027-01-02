// PROBE ONLY (never lands).
import ClassicComponent, { setComponentTemplate } from '@ember/component';
import GlimmerComponent from '@glimmer/component';
import { set } from '@ember/object';
import { precompileTemplate } from '@ember/template-compilation';
import { tracked } from '@glimmer/tracking';
import {
  moduleFor,
  RenderingTestCase,
  runTask,
  runDestroy,
  expectClassicComponentDeprecation,
} from 'internal-test-helpers';

let events = [];
let instances = {};
function hooked(name) {
  return class extends ClassicComponent {
    init() {
      super.init(...arguments);
      instances[name] = this;
    }
    didInsertElement() {
      super.didInsertElement(...arguments);
      events.push(name + ':dIE');
    }
    willDestroyElement() {
      super.willDestroyElement(...arguments);
      events.push(name + ':wDE' + (this.element && this.element.isConnected ? '' : '(detached)'));
    }
    willClearRender() {
      super.willClearRender(...arguments);
      events.push(name + ':wCR');
    }
    didDestroyElement() {
      super.didDestroyElement(...arguments);
      events.push(name + ':dDE' + (this.element ? '(el)' : ''));
    }
    willDestroy() {
      super.willDestroy(...arguments);
      events.push(name + ':wD');
    }
  };
}

const Child = setComponentTemplate(precompileTemplate('child', { strictMode: true }), hooked('child'));
const Parent = setComponentTemplate(
  precompileTemplate('parent[<Child />{{yield}}]', { strictMode: true, scope: () => ({ Child }) }),
  hooked('parent')
);
const Other = setComponentTemplate(precompileTemplate('other', { strictMode: true }), hooked('other'));
const Leaf = hooked('leaf');
class BodyParent extends hooked('body') {
  <template>body[<Child />]</template>
}
class GlimmerParent extends GlimmerComponent {
  willDestroy() {
    super.willDestroy(...arguments);
    events.push('glimmer:wD');
  }
  <template>glimmer[<Parent />]</template>
}

class State {
  @tracked show = true;
  @tracked items = [{ id: 'a' }, { id: 'b' }];
  @tracked definition = Parent;
}

function diag(assert, out) {
  let all = out.join(' | ');
  for (let i = 0; i < 4; i++) {
    if (all.length > i * 390) assert.strictEqual(all.slice(i * 390, (i + 1) * 390), '', 'DIAG');
  }
}

moduleFor(
  'zzprobe life',
  class extends RenderingTestCase {
    run(assert, Outer, steps) {
      expectClassicComponentDeprecation();
      events = [];
      instances = {};
      let out = [];
      let step = (label, fn) => {
        events = [];
        try {
          fn();
          out.push(label + '=' + this.element.textContent.replace(/\s+/g, '') + ' {' + events.join(' ') + '}');
        } catch (e) {
          out.push(label + ' ERR ' + String(e && e.message).slice(0, 160) + ' {' + events.join(' ') + '}');
        }
      };
      step('render', () => {
        this.owner.register('component:x-outer', Outer);
        this.render('<XOuter />');
      });
      for (let [label, fn] of steps) step(label, () => runTask(fn));
      diag(assert, out);
    }
    ['@test if'](assert) {
      let state = new State();
      this.run(assert, <template>{{#if state.show}}<Parent />{{/if}}</template>, [
        ['hide', () => (state.show = false)],
        ['show', () => (state.show = true)],
        ['hide2', () => (state.show = false)],
      ]);
    }
    ['@test if with text'](assert) {
      let state = new State();
      this.run(assert, <template>{{#if state.show}}a<Parent />b<Other />{{/if}}</template>, [
        ['hide', () => (state.show = false)],
      ]);
    }
    ['@test if else'](assert) {
      let state = new State();
      this.run(assert, <template>{{#if state.show}}<Parent />{{else}}<Other />{{/if}}</template>, [
        ['hide', () => (state.show = false)],
        ['show', () => (state.show = true)],
      ]);
    }
    ['@test each'](assert) {
      let state = new State();
      this.run(
        assert,
        <template>{{#each state.items key='id' as |item|}}<Parent>{{item.id}}</Parent>{{/each}}</template>,
        [
          ['remove first', () => (state.items = state.items.slice(1))],
          ['clear', () => (state.items = [])],
        ]
      );
    }
    ['@test each with text'](assert) {
      let state = new State();
      this.run(
        assert,
        <template>{{#each state.items key='id' as |item|}}{{item.id}}:<Parent />{{/each}}</template>,
        [['remove first', () => (state.items = state.items.slice(1))]]
      );
    }
    ['@test dynamic'](assert) {
      let state = new State();
      this.run(assert, <template><state.definition /></template>, [
        ['swap', () => (state.definition = Other)],
        ['back', () => (state.definition = Parent)],
      ]);
    }
    ['@test glimmer parent'](assert) {
      let state = new State();
      this.run(assert, <template>{{#if state.show}}<GlimmerParent />{{/if}}</template>, [
        ['hide', () => (state.show = false)],
      ]);
    }
    ['@test class body parent'](assert) {
      let state = new State();
      this.run(assert, <template>{{#if state.show}}<BodyParent />{{/if}}</template>, [
        ['hide', () => (state.show = false)],
      ]);
    }
    ['@test no template leaf with block'](assert) {
      let state = new State();
      this.run(assert, <template>{{#if state.show}}<Leaf><Child /></Leaf>{{/if}}</template>, [
        ['hide', () => (state.show = false)],
      ]);
    }
    ['@test clear render'](assert) {
      let state = new State();
      this.run(assert, <template><Parent />{{#if state.show}}<Other />{{/if}}</template>, []);
      let out = [];
      events = [];
      try {
        runDestroy(this.root);
        out.push('destroy {' + events.join(' ') + '}');
      } catch (e) {
        out.push('destroy ERR ' + String(e && e.message).slice(0, 160));
      }
      diag(assert, out);
    }
    ['@test by name in a template string'](assert) {
      expectClassicComponentDeprecation();
      events = [];
      let out = [];
      try {
        this.owner.register('component:x-parent', Parent);
        this.owner.register('component:x-other', Other);
        this.render('{{#if this.show}}<XParent />{{else}}<XOther />{{/if}}', { show: true });
        out.push('render {' + events.join(' ') + '}');
        events = [];
        runTask(() => set(this.context, 'show', false));
        out.push('hide=' + this.element.textContent + ' {' + events.join(' ') + '}');
        events = [];
        runDestroy(this.root);
        out.push('destroy {' + events.join(' ') + '}');
      } catch (e) {
        out.push('ERR ' + String(e && e.message).slice(0, 200));
      }
      diag(assert, out);
    }
  }
);

// ---- class names
let shape = null;
function named(Base) {
  return class extends Base {
    init() {
      super.init(...arguments);
      shape = this;
    }
  };
}
const TPL = () => precompileTemplate('x', { strictMode: true });
const Names = setComponentTemplate(
  TPL(),
  named(
    class extends ClassicComponent {
      classNames = ['box'];
    }
  )
);
const Bindings = setComponentTemplate(
  TPL(),
  named(
    class extends ClassicComponent {
      classNames = ['box'];
      classNameBindings = ['active', 'kind:is-kind:no-kind', 'flag::off', 'dyn'];
      active = true;
      kind = true;
      flag = false;
      dyn = 'dynamic';
    }
  )
);
const BindingsExtend = setComponentTemplate(
  TPL(),
  named(
    ClassicComponent.extend({
      classNames: ['box'],
      classNameBindings: ['active', 'kind:is-kind:no-kind', 'flag::off', 'dyn'],
      active: true,
      kind: true,
      flag: false,
      dyn: 'dynamic',
    })
  )
);
const Tagless = setComponentTemplate(
  precompileTemplate('<div class="inner {{this.extra}}" ...attributes>x</div>', { strictMode: true }),
  named(
    class extends ClassicComponent {
      tagName = '';
      extra = 'own';
    }
  )
);
class ClassState {
  @tracked cls = 'one';
}

moduleFor(
  'zzprobe classes',
  class extends RenderingTestCase {
    classes() {
      return [...this.element.querySelectorAll('[data-t], .inner')].map((e) => e.className).join(' ~ ');
    }
    run(assert, Outer, extraSteps = []) {
      expectClassicComponentDeprecation();
      shape = null;
      let out = [];
      let step = (label, fn) => {
        try {
          fn();
          out.push(label + '=' + this.classes());
        } catch (e) {
          out.push(label + ' ERR ' + String(e && e.message).slice(0, 160));
        }
      };
      step('render', () => {
        if (Outer !== null) {
          this.owner.register('component:x-outer', Outer);
          this.render('<XOuter />');
        }
      });
      for (let [label, fn] of extraSteps) step(label, () => runTask(fn));
      diag(assert, out);
    }
    own() {
      return [
        ['active=false', () => set(shape, 'active', false)],
        ['kind=false', () => set(shape, 'kind', false)],
        ['flag=true', () => set(shape, 'flag', true)],
        ['dyn=other', () => set(shape, 'dyn', 'other')],
        ['dyn=null', () => set(shape, 'dyn', null)],
      ];
    }
    ['@test names static class'](assert) {
      this.run(assert, <template><Names class='extra' data-t /></template>);
    }
    ['@test bindings no class'](assert) {
      this.run(assert, <template><Bindings data-t /></template>, this.own());
    }
    ['@test bindings static class'](assert) {
      this.run(assert, <template><Bindings class='extra' data-t /></template>, this.own());
    }
    ['@test bindings extend static class'](assert) {
      this.run(assert, <template><BindingsExtend class='extra' data-t /></template>, this.own());
    }
    ['@test bindings dynamic class'](assert) {
      let state = new ClassState();
      this.run(assert, <template><Bindings class={{state.cls}} data-t /></template>, [
        ['cls=two', () => (state.cls = 'two')],
        ...this.own(),
        ['cls=three', () => (state.cls = 'three')],
      ]);
    }
    ['@test bindings concat class'](assert) {
      let state = new ClassState();
      this.run(assert, <template><Bindings class='extra {{state.cls}}' data-t /></template>, [
        ['cls=two', () => (state.cls = 'two')],
        ['active=false', () => set(shape, 'active', false)],
      ]);
    }
    ['@test tagless'](assert) {
      let state = new ClassState();
      this.run(assert, <template><Tagless class='extra {{state.cls}}' /></template>, [
        ['cls=two', () => (state.cls = 'two')],
        ['extra=changed', () => set(shape, 'extra', 'changed')],
      ]);
    }
    ['@test by name'](assert) {
      expectClassicComponentDeprecation();
      let out = [];
      try {
        this.owner.register('component:x-bindings', Bindings);
        this.owner.register('component:x-names', Names);
        this.render(
          '<XBindings class="extra" data-t />{{x-bindings class="extra" data-t="1"}}{{x-bindings class=this.cls}}{{x-bindings classNames="extra"}}{{#x-bindings class="extra"}}b{{/x-bindings}}<XNames class="extra" />{{x-names class="extra"}}<XBindings class={{this.cls}} />',
          { cls: 'one' }
        );
        let all = () => [...this.element.children].map((e) => e.className).join(' ~ ');
        out.push('render=' + all());
        runTask(() => set(this.context, 'cls', 'two'));
        out.push('cls=two=' + all());
        runTask(() => set(shape, 'active', false));
        out.push('active=false=' + all());
      } catch (e) {
        out.push('ERR ' + String(e && e.message).slice(0, 200));
      }
      diag(assert, out);
    }
  }
);
