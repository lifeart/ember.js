// PROBE (scratch only): which renderComponent branches leak their components.
import { renderComponent } from '@ember/renderer';
import { run } from '@ember/runloop';
import Component from '@glimmer/component';
import { destroy, registerDestructor } from '@ember/destroyable';
import { tracked } from '@glimmer/tracking';
import { module, test } from 'qunit';
import { settled } from '@ember/test-helpers';

module('block rerender destroyables', function () {
  for (let [name, initial, update] of [
    ['A: branch shown by an update', false, true],
    ['B: branch shown at first render', true, null],
  ]) {
    test(`PROBE ${name}`, async function (assert) {
      class State {
        @tracked show = initial;
      }
      let state = new State();
      let events = [];
      class Child extends Component {
        constructor(owner, args) {
          super(owner, args);
          events.push(`created owner=${typeof owner}`);
          registerDestructor(this, () => events.push('destroyed'));
        }
      }
      let owner = {};
      let element = document.createElement('div');
      document.querySelector('#qunit-fixture').append(element);
      let result = renderComponent(
        <template>{{#if state.show}}<Child />{{/if}}</template>,
        { into: element, owner }
      );
      if (update !== null) {
        run(() => (state.show = update));
        await settled();
      }
      result.destroy();
      destroy(owner);
      await settled();
      assert.ok(false, `PROBE ${name}: ${events.join(', ')}`);
    });
  }
});
