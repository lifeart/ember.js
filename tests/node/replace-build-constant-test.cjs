'use strict';

// scripts/replace-build-constant.mjs: a build constant is inlined where the
// code references it, and only there.

QUnit.module('inlining a build constant', function (hooks) {
  let inlineConstant;

  hooks.before(async function () {
    ({ inlineConstant } = await import('../../scripts/replace-build-constant.mjs'));
  });

  let inline = (code) => inlineConstant(code, 'module.ts', '__GXT_MODE__', 'false');

  QUnit.test('a reference becomes the value', function (assert) {
    assert.strictEqual(
      inline('if (__GXT_MODE__) run();\nlet on = !__GXT_MODE__ && ready;'),
      'if (false) run();\nlet on = !false && ready;'
    );
  });

  QUnit.test('a substitution of a template literal is a reference', function (assert) {
    assert.strictEqual(
      inline('let name = `${__GXT_MODE__ ? "@skip" : "@test"} it renders`;'),
      'let name = `${false ? "@skip" : "@test"} it renders`;'
    );
  });

  QUnit.test(
    'a string, template text, a regular expression and a comment are kept',
    function (assert) {
      let code = [
        "let a = '__GXT_MODE__';",
        'let b = "if (__GXT_MODE__)";',
        'let c = `__GXT_MODE__ is ${__GXT_MODE__}`;',
        'let d = /__GXT_MODE__/;',
        '// inlined: __GXT_MODE__',
        '/* __GXT_MODE__ */',
      ].join('\n');

      assert.strictEqual(
        inline(code),
        [
          "let a = '__GXT_MODE__';",
          'let b = "if (__GXT_MODE__)";',
          'let c = `__GXT_MODE__ is ${false}`;',
          'let d = /__GXT_MODE__/;',
          '// inlined: __GXT_MODE__',
          '/* __GXT_MODE__ */',
        ].join('\n')
      );
    }
  );

  QUnit.test('a member name, a key, a declaration and a write are kept', function (assert) {
    let code = [
      'declare const __GXT_MODE__: boolean;',
      'globalThis.__GXT_MODE__ = true;',
      'let flags = { __GXT_MODE__: 1 };',
      '__GXT_MODE__ = true;',
      'class Flags { __GXT_MODE__ = 1; }',
    ].join('\n');

    assert.strictEqual(inline(code), code);
  });

  QUnit.test('a shorthand property keeps its key', function (assert) {
    assert.strictEqual(
      inline('let flags = { __GXT_MODE__ };'),
      'let flags = { __GXT_MODE__: false };'
    );
  });

  QUnit.test('a module that does not parse fails', function (assert) {
    assert.throws(
      () => inline('<template>{{if __GXT_MODE__ "a"}}</template>'),
      /cannot parse module\.ts to inline __GXT_MODE__/
    );
  });
});
