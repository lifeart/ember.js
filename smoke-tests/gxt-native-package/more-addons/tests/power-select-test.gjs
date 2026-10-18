import { module, test } from 'qunit';
import { setupRenderingTest } from 'ember-qunit';
import { find, render } from '@ember/test-helpers';
import BasicDropdownWormhole from 'ember-basic-dropdown/components/basic-dropdown-wormhole';
import { selectChoose } from 'ember-power-select/test-support';
import { CitySelect } from '../app/templates/power-select.gjs';

// This test fails, and tests/index.js leaves it out unless the URL of the
// test page asks for it: its assertions hold, and then the render of the
// test is torn down and an earlier render of the block of the select's
// trigger, which is still alive, updates once more and finds no owner.
module('More addons | ember-power-select', function (hooks) {
  setupRenderingTest(hooks);

  test('selectChoose() picks an option', async function (assert) {
    await render(
      <template>
        <CitySelect />
        <BasicDropdownWormhole />
      </template>
    );

    assert.strictEqual(find('[data-test-city]').textContent, 'Lisbon');

    await selectChoose('[data-test-power-select]', 'Madrid');

    assert.strictEqual(find('[data-test-city]').textContent, 'Madrid');
    assert.strictEqual(find('.ember-power-select-selected-item').textContent.trim(), 'Madrid');
    assert.strictEqual(find('.ember-power-select-option'), null);
  });
});
