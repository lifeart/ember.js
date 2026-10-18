/**
 * A block whose head is a one-word name invokes the component of that name
 * (compat, GXT_MODE).
 *
 * In a loose-mode template Glimmer resolves the head of a block that is no
 * keyword and no name in scope as a component, by its name, whatever its
 * spelling: `{{#wrap}}…{{/wrap}}` invokes the component `wrap` as
 * `{{#foo-bar}}…{{/foo-bar}}` invokes `foo-bar`, with its hash, its positional
 * params, its block params and its `{{else}}` block, and a name that resolves
 * to no component is an error.
 *
 * A Handlebars raw block, `{{{{wrap}}}}…{{{{/wrap}}}}`, is such a block: its
 * body is the text and the elements of the source, and a mustache in it is
 * text.
 *
 * The test page loads this file only in GXT builds (`virtual:gxt-tests`).
 */
import {
  moduleFor,
  RenderingTestCase,
  runTask,
  expectClassicComponentDeprecation,
} from 'internal-test-helpers';
import ClassicComponent from '@ember/component';
import templateOnly from '@ember/component/template-only';
import { set } from '@ember/object';
import { precompileTemplate } from '@ember/template-compilation';
import { setComponentTemplate } from '@glimmer/manager';

moduleFor(
  'GXT blocks by name',
  class extends RenderingTestCase {
    registerLayout(name: string, layout: string, definition: object = templateOnly()): void {
      this.owner.register(
        `component:${name}`,
        setComponentTemplate(precompileTemplate(layout) as any, definition)
      );
    }

    ['@test a one-word block invokes the component of that name']() {
      this.registerLayout('wrap', '({{@k}}:{{yield}})');
      this.render('[{{#wrap k=this.k}}hi {{this.x}}{{/wrap}}]', { k: 1, x: 'X' });
      this.assertText('[(1:hi X)]');

      runTask(() => set(this.context, 'k', 2));
      this.assertText('[(2:hi X)]');

      runTask(() => set(this.context, 'x', 'Y'));
      this.assertText('[(2:hi Y)]');
    }

    ['@test a one-word block passes its {{else}} block']() {
      this.registerLayout(
        'cond',
        '{{#if @on}}Yes:{{yield}}{{else}}No:{{yield to="inverse"}}{{/if}}'
      );
      this.render('{{#cond on=this.on}}A{{else}}B{{/cond}}', { on: true });
      this.assertText('Yes:A');

      runTask(() => set(this.context, 'on', false));
      this.assertText('No:B');
    }

    ['@test a one-word block passes its positional params']() {
      expectClassicComponentDeprecation();
      this.registerLayout(
        'pair',
        '{{this.first}}+{{this.second}}={{yield}}',
        class extends ClassicComponent {
          static positionalParams = ['first', 'second'];
          tagName = '';
        }
      );
      this.render('{{#pair "a" this.b}}x{{/pair}}', { b: 'b' });
      this.assertText('a+b=x');

      runTask(() => set(this.context, 'b', 'c'));
      this.assertText('a+c=x');
    }

    ['@test a one-word block in an element and in another block']() {
      this.registerLayout('wrap', '({{@k}}:{{yield}})');
      this.render('<p>{{#if this.on}}{{#wrap k=1}}{{#wrap k=2}}x{{/wrap}}{{/wrap}}{{/if}}</p>', {
        on: true,
      });
      this.assertHTML('<p>(1:(2:x))</p>');

      runTask(() => set(this.context, 'on', false));
      this.assertHTML('<p></p>');
    }

    ['@test a one-word block gets the params of each yield']() {
      this.registerLayout('twice', '{{yield @first 1}}|{{yield "" 2}}');
      this.render('{{#twice first=this.first as |s n|}}[{{s}}-{{n}}]{{/twice}}', { first: 'foo' });
      this.assertText('[foo-1]|[-2]');

      runTask(() => set(this.context, 'first', 'bar'));
      this.assertText('[bar-1]|[-2]');
    }

    ['@test a one-word block with an {{else}} block gets its params']() {
      this.registerLayout(
        'cond',
        '{{#if @on}}Yes:{{yield @value}}{{else}}No:{{yield to="inverse"}}{{/if}}'
      );
      this.render('{{#cond on=this.on value=42 as |v|}}A{{v}}{{else}}B{{/cond}}', { on: true });
      this.assertText('Yes:A42');

      runTask(() => set(this.context, 'on', false));
      this.assertText('No:B');
    }

    ['@test a one-word block naming no component is an error'](assert: QUnit['assert']) {
      assert.throws(
        () => this.render('{{#nope}}x{{/nope}}'),
        /Attempted to resolve `nope`, which was expected to be a component, but nothing was found/
      );
    }

    ['@test a block param of the name is what the block invokes']() {
      this.registerLayout('wrap', '({{@k}}:{{yield}})');
      this.registerLayout('other', '[{{@k}}:{{yield}}]');
      this.render('{{#let (component "other" k=3) as |wrap|}}{{#wrap}}x{{/wrap}}{{/let}}');
      this.assertText('[3:x]');
    }

    ['@test a raw block yields its body with mustaches as text']() {
      this.registerLayout('wrap', '({{yield}})');
      this.render('[{{{{wrap}}}}hi {{this.x}}{{{{/wrap}}}}]', { x: 'X' });
      this.assertHTML('[(hi {{this.x}})]');
      this.assertStableRerender();
    }

    ['@test a raw block takes arguments and its body keeps its elements']() {
      this.registerLayout('wrap', '({{@k}}:{{yield}})');
      this.render('{{{{wrap k=2}}}}<b>{{x}}</b>{{{{/wrap}}}}');
      this.assertHTML('(2:<b>{{x}}</b>)');
      this.assertStableRerender();
    }
  }
);
