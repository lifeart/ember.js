import { defineConfig } from 'vite';
import { babel } from '@rollup/plugin-babel';
import { emberGxtNative } from 'ember-source/vite';

export default defineConfig({
  // Babel (below) compiles the app's .js and .ts files, as in an Embroider
  // app: Vite's own esbuild transform would lower decorators its own way.
  esbuild: false,
  // esbuild is also Vite's default minifier: without it, name another one.
  build: { minify: 'terser' },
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
  ],
});
