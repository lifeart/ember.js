import { module, test } from 'qunit';
import { renderComponent, renderSettled } from '@ember/renderer';
import App from '../app/app.js';
import Counter from '../app/components/counter.gjs';

module('Counter', function (hooks) {
  // An owner for the component: an instance of the app that does not start
  // routing, so `@service` injections resolve as they do in the running app.
  hooks.beforeEach(async function () {
    this.app = App.create({ autoboot: false, rootElement: '#qunit-fixture' });
    await this.app.boot();
    this.owner = this.app.buildInstance();
    await this.owner.boot();
  });

  hooks.afterEach(function () {
    this.app.destroy();
  });

  test('a click updates the count and the clicks service', async function (assert) {
    const into = document.querySelector('#qunit-fixture');
    renderComponent(Counter, { into, owner: this.owner });
    assert.strictEqual(into.querySelector('[data-test-count]').textContent, 'Count: 0');

    into.querySelector('[data-test-increment]').click();
    await renderSettled();

    assert.strictEqual(into.querySelector('[data-test-count]').textContent, 'Count: 1');
    assert.strictEqual(this.owner.lookup('service:clicks').total, 1);
  });

  test('a template written in the test renders', async function (assert) {
    const into = document.querySelector('#qunit-fixture');
    const Pair = <template><Counter /><Counter /></template>;
    renderComponent(Pair, { into, owner: this.owner });

    assert.strictEqual(into.querySelectorAll('[data-test-increment]').length, 2);
  });
});
