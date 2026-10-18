// @ts-check
import { defineConfig } from 'vite';
import { babel } from '@rollup/plugin-babel';
import { buildMacros } from '@embroider/macros/babel';
import { appEmberSatisfiesMacro, emberGxtNative } from 'ember-source/vite';

// The addons the tests use. Their code calls the build-time macros of
// @embroider/macros, which the second babel block below evaluates.
const TEST_ADDONS = ['@ember/test-helpers', '@ember/test-waiters', 'ember-qunit'];

export default defineConfig({
  // Babel (below) compiles the app's .js and .ts files, as in an Embroider
  // app: Vite's own esbuild transform would lower decorators its own way.
  esbuild: false,
  // esbuild is also Vite's default minifier: without it, name another one.
  build: { minify: 'terser' },
  // The dev server serves these file by file, through the plugins below: its
  // dependency pre-bundling would skip them.
  optimizeDeps: { exclude: TEST_ADDONS },
  plugins: [
    // Resolves Ember into the package and compiles .gjs / .gts files.
    emberGxtNative(),
    // TypeScript syntax and decorators (`@tracked`, `@service`) in .js / .ts.
    babel({
      babelHelpers: 'bundled',
      extensions: ['.js', '.ts'],
      include: ['app/**', 'tests/**'],
      configFile: false,
      babelrc: false,
      plugins: [
        [
          '@babel/plugin-transform-typescript',
          { allowDeclareFields: true, onlyRemoveTypeImports: true },
        ],
        ['module:decorator-transforms', { runtime: { import: 'decorator-transforms/runtime' } }],
      ],
    }),
    // The macros in the test addons, and in the runtime of @embroider/macros.
    babel({
      babelHelpers: 'bundled',
      include: [...TEST_ADDONS, '@embroider/macros'].map(
        (name) => new RegExp(`/node_modules/${name}/`)
      ),
      configFile: false,
      babelrc: false,
      // `appEmberSatisfiesMacro` first: it answers the macro that asks for the
      // app's Ember version, which @embroider/macros cannot read from a
      // package that is not named `ember-source`.
      plugins: [appEmberSatisfiesMacro, ...buildMacros().babelMacros],
    }),
  ],
});
