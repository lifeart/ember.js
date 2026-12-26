import { module, test } from 'qunit';
import { setupRenderingTest } from 'ember-qunit';
import { click, render } from '@ember/test-helpers';
import BasicDropdownWormhole from 'ember-basic-dropdown/components/basic-dropdown-wormhole';
import Addons from '../app/components/addons.gjs';

module('Addons', function (hooks) {
  setupRenderingTest(hooks);

  test('the helpers follow the tracked array, and the dropdown opens and closes', async function (assert) {
    await render(
      <template>
        <Addons />
        <BasicDropdownWormhole />
      </template>
    );
    assert.strictEqual(this.element.querySelector('[data-test-sum]').textContent, '11');
    assert.strictEqual(this.element.querySelector('[data-test-items]').style.color, 'green');
    assert.strictEqual(this.element.querySelector('[data-test-content]'), null);

    await click('[data-test-add-item]');

    assert.strictEqual(this.element.querySelector('[data-test-sum]').textContent, '12');
    assert.strictEqual(this.element.querySelector('[data-test-items]').style.color, 'blue');

    await click('[data-test-trigger]');

    assert.strictEqual(
      this.element.querySelector('[data-test-content]').textContent.trim(),
      '2 in the menu'
    );

    await click('[data-test-trigger]');

    assert.strictEqual(this.element.querySelector('[data-test-content]'), null);
  });
});
