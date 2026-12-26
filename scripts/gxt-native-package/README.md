# {{name}}

Ember `{{version}}` built to run on [`@lifeart/gxt`](https://github.com/lifeart/glimmer-next)
instead of the Glimmer VM: the `gxt-native` build of `ember-source`
(`EMBER_RENDER_BACKEND=gxt-native`). Templates compile to gxt's reactive DOM
code and `@tracked` / tags are gxt cells, so there is one reactive system and
no VM in the app bundle.

It is for modern apps built with Vite: Glimmer and template-only components in
`.gjs` / `.gts` files, the router, services, helpers, modifiers and tracked
state. ember-cli and `@embroider/vite` builds are not supported.

**Preview.** Not covered by Ember's SemVer guarantees.

This guide is checked on CI. `smoke-tests/gxt-native-package/guide-check.mjs`
in the ember.js repository runs the commands below as they are written and
compares the file listings with the starter app.

## 1. Get the package

The package is not on npm. Its dependencies are: `@lifeart/gxt`
`{{gxtVersion}}`, and the packages its type declarations import.

### Build it

You need a checkout of ember.js that has
`scripts/build-gxt-native-package.mjs`, Node 20.19 or newer, and pnpm 10 (the
`packageManager` field of the repository's `package.json` names the exact
version). In the checkout:

<!-- guide:run package cwd=. -->

```sh
pnpm install
pnpm build:types
node scripts/build-gxt-native-package.mjs --pack ../gxt-native
```

The last command writes `../gxt-native/{{name}}-{{version}}.tgz` (about
1 MB). On CI, `pnpm build:types` and the build take about 15 seconds each.

### Or download it

The `GXT native` workflow of the repository uploads the tarball of every run
as the artifact `ember-source-gxt-native`:

<!-- guide:example needs a finished workflow run -->

```sh
gh run download <run id> --repo emberjs/ember.js --name ember-source-gxt-native --dir gxt-native
```

## 2. Start a new app

The tarball holds a starter app in `starter/` (in the repository:
`smoke-tests/gxt-native-package/starter/`). In the directory that holds the
tarball (`../gxt-native` after the build above):

<!-- guide:run new-app cwd=../gxt-native -->

```sh
mkdir my-app
tar -xzf ember-source-gxt-native-*.tgz -C my-app --strip-components=2 package/starter
cp ember-source-gxt-native-*.tgz my-app/ember-source-gxt-native.tgz
```

The app installs the package from that copy of the tarball. In `my-app`:

<!-- guide:run install-build cwd=../gxt-native/my-app -->

```sh
npm install
npm run build
```

`npm run build` writes the production build to `dist/`. Serve it:

<!-- guide:serve preview cwd=../gxt-native/my-app -->

```sh
npm run preview
```

Or start the dev server:

<!-- guide:serve dev cwd=../gxt-native/my-app -->

```sh
npm run dev
```

Both print the URL they serve. The page shows a greeting, a counter and a link
to a second route.

pnpm works as well. The same app with pnpm, again from the directory that
holds the tarball:

<!-- guide:run pnpm cwd=../gxt-native -->

```sh
mkdir my-pnpm-app
tar -xzf ember-source-gxt-native-*.tgz -C my-pnpm-app --strip-components=2 package/starter
cp ember-source-gxt-native-*.tgz my-pnpm-app/ember-source-gxt-native.tgz
cd my-pnpm-app
pnpm install
pnpm build
pnpm exec playwright install chromium
pnpm test
```

(`pnpm test` runs the app's tests on the dev server; see [Tests](#tests).)
Yarn is not exercised.

### The files of the app

`package.json`:

<!-- guide:file starter/package.json -->

```json
{
  "name": "my-app",
  "version": "0.0.0",
  "private": true,
  "type": "module",
  "scripts": {
    "dev": "vite",
    "build": "vite build",
    "preview": "vite preview",
    "test": "node tests/run.mjs"
  },
  "dependencies": {
    "decorator-transforms": "^2.3.2",
    "ember-source": "file:./ember-source-gxt-native.tgz",
    "ember-strict-application-resolver": "^0.2.0"
  },
  "devDependencies": {
    "@babel/core": "^7.24.4",
    "@babel/plugin-transform-typescript": "^7.26.8",
    "@ember/test-helpers": "^5.8.1",
    "@embroider/macros": "^1.20.2",
    "@rollup/plugin-babel": "^6.0.4",
    "ember-qunit": "^9.3.0",
    "playwright": "^1.59.1",
    "qunit": "^2.19.4",
    "terser": "^5.42.0",
    "vite": "^7.0.0"
  }
}
```

- `ember-source` is this package. It replaces the classic `ember-source` and
  is installed under that name, so addons that peer-depend on `ember-source`
  are satisfied.
- `@lifeart/gxt` is not listed. The package depends on the exact version it
  was built with, and the preset resolves every `@lifeart/gxt` import to that
  copy.
- `@glimmer/component` is not listed. The package ships its own copy, and the
  preset resolves every `@glimmer/component` import to it, also the imports of
  addons that depend on another version.
- `decorator-transforms` is listed because compiled `.gjs` / `.gts` modules
  import `decorator-transforms/runtime`, and the babel block below uses its
  plugin.
- `vite` `^7.0.0` is the peer range of the package. npm refuses to install
  the package next to Vite 8.
- `terser` minifies the production build (see `vite.config.mjs`).
- `@ember/test-helpers`, `ember-qunit`, `qunit` and `playwright` are used by
  the tests only, and `@embroider/macros` by the build of the first two (see
  [Tests](#tests)).

`vite.config.mjs`:

<!-- guide:file starter/vite.config.mjs -->

```js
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
```

`emberGxtNative()`:

- resolves Ember's modules (`@ember/*`, `@glimmer/tracking`, …) into the
  package: `dist/dev` for the dev server and `vite build --mode development`,
  `dist/prod` otherwise;
- resolves `@glimmer/component` and `@lifeart/gxt` to the copies of the
  package, so the bundle holds one of each;
- compiles `.gjs` / `.gts` files and build-time `precompileTemplate()` calls
  with the gxt compiler, under the flags the package was built with
  (`dist/gxt-native-contract.json`). It lowers the decorators of `.gjs` /
  `.gts` files itself.

It takes two options. `mode: 'development' | 'production'` picks the dist and
the compile mode instead of Vite's mode. `disableHMR: true` leaves gxt's
hot-reload code out of a development compile; hot reload is not exercised by
the package checks.

`optimizeDeps.exclude`, the second babel block and `appEmberSatisfiesMacro`
are there for the addons the tests use; see [Tests](#tests).

`app/app.js`:

<!-- guide:file starter/app/app.js -->

```js
import Application from 'ember-strict-application-resolver';

export default class App extends Application {
  // Everything the app looks up by name (`service:clicks`, `route:about`,
  // `template:index`, …). Components, helpers and modifiers are imported where
  // they are used.
  modules = {
    ...import.meta.glob('./router.js', { eager: true }),
    ...import.meta.glob('./routes/*.{js,ts}', { eager: true }),
    ...import.meta.glob('./services/*.{js,ts}', { eager: true }),
    ...import.meta.glob('./templates/*.{gjs,gts}', { eager: true }),
  };
}
```

The rest: `index.html` loads `app/main.js`, which creates the application with
`app/config/environment.js` (a plain module). `app/router.js` maps the `about`
route. `app/templates/*.gjs` are the route templates, `app/routes/about.js` a
route with a model, `app/services/clicks.ts` a service,
`app/components/counter.gjs` a Glimmer component with `@tracked` state and
`{{on}}`, `app/components/greeting.gts` a typed one. `tests/` is described
below.

## 3. Move an existing Vite app

This is for an app built with `@embroider/vite`. The build is replaced, not
extended. Before you start: an app that needs a v1 addon (one that ember-cli
builds), `.hbs` files or classic components cannot move as it is; see
[Not supported](#not-supported).

1. `package.json`: remove the classic `ember-source`, `@embroider/vite`,
   `@embroider/compat`, `@embroider/core`, `ember-cli` and the `ember-cli-*`
   addons, `babel-plugin-ember-template-compilation`, `ember-resolver` and
   `@embroider/config-meta-loader`. Add the dependencies of the starter's
   `package.json` and put the tarball where its `ember-source` entry points.
2. `vite.config.mjs`: use the starter's. The preset fails the build when it
   finds the plugins of `@embroider/vite` (`ember()`, `classicEmberSupport()`,
   `templateTag()`, `hbs()`, `resolver()`). Delete `babel.config.cjs`: the
   starter's config does not read it, and its
   `babel-plugin-ember-template-compilation` compiles templates for the Glimmer
   VM, which this package does not have. `ember-cli-build.js` and `config/` are
   not read.
3. `index.html`: load the app with
   `<script type="module" src="/app/main.js"></script>` (the starter's
   `app/main.js`) and remove the `{{content-for}}` placeholders and the
   `/@embroider/virtual/…` tags; nothing fills them.
4. `app/app.js`: extend `ember-strict-application-resolver` and list the
   modules with `import.meta.glob`, as the starter does.
   `@embroider/virtual/compat-modules` is a module of `@embroider/vite`'s
   resolver and does not exist here.
5. `app/config/environment.js`: a plain module, as the starter's.
6. Templates: move every `.hbs` file into a `.gjs` / `.gts` file. A route
   template is the default export of `app/templates/<route>.gjs` and receives
   `@model` and `@controller`.
7. Replace classic components (`@ember/component`), `<Input>` and `<Textarea>`
   with Glimmer components and plain elements; they throw when used.

Of these steps, CI exercises the result (the starter app) and the refusals of
step 2. The migration of a real Embroider app is not exercised. Neither are
imports of the app by its package name (the starter imports by relative path),
initializers, `ember-resolver`, and v2 addons other than the starter's (see
[Not supported](#not-supported)).

## TypeScript

- `.gts` files are compiled by the preset; the Babel TypeScript preset that
  `@lifeart/gxt` depends on removes the types.
- `.ts` files are compiled by the babel block of `vite.config.mjs`
  (`@babel/plugin-transform-typescript`). Keep `esbuild: false`, as an
  Embroider app has it, and `build.minify: 'terser'` with it: Vite's default
  minifier is esbuild, and the preset fails a production build that would not
  be minified.
- The `typescript` package is not needed to build: the starter has a `.ts` and
  a `.gts` file and does not install it.
- The package ships Ember's type declarations (`types/stable`) and those of
  `ember-source/vite`. Type checking an app against them (`tsc`, Glint) is not
  exercised.

## Tests

The starter's tests use `@ember/test-helpers` and `ember-qunit`. A rendering
test, `tests/counter-test.gjs`:

<!-- guide:file starter/tests/counter-test.gjs -->

```gjs
import { module, test } from 'qunit';
import { setupRenderingTest } from 'ember-qunit';
import { click, render } from '@ember/test-helpers';
import Counter from '../app/components/counter.gjs';

module('Counter', function (hooks) {
  setupRenderingTest(hooks);

  test('a click updates the count and the clicks service', async function (assert) {
    await render(<template><Counter /></template>);
    assert.strictEqual(this.element.querySelector('[data-test-count]').textContent, 'Count: 0');

    await click('[data-test-increment]');

    assert.strictEqual(this.element.querySelector('[data-test-count]').textContent, 'Count: 1');
    assert.strictEqual(this.owner.lookup('service:clicks').total, 1);
  });
});
```

An application test, `tests/navigation-test.js`:

<!-- guide:file starter/tests/navigation-test.js -->

```js
import { module, test } from 'qunit';
import { setupApplicationTest } from 'ember-qunit';
import { click, currentURL, visit } from '@ember/test-helpers';

module('Navigation', function (hooks) {
  setupApplicationTest(hooks);

  test('the about route shows the clicks counted on the index route', async function (assert) {
    await visit('/');
    assert.strictEqual(currentURL(), '/');

    await click('[data-test-increment]');
    await click('[data-test-link-about]');

    assert.strictEqual(currentURL(), '/about');
    assert.strictEqual(
      this.element.querySelector('[data-test-about]').textContent,
      'Clicks so far: 1'
    );
  });
});
```

`tests/index.js` does what the `tests/test-helper.js` of an Ember app does:

<!-- guide:file starter/tests/index.js -->

```js
import QUnit from 'qunit';
import { setApplication } from '@ember/test-helpers';
import { start } from 'ember-qunit';
import App from '../app/app.js';
import config from '../app/config/environment.js';
import './counter-test.gjs';
import './navigation-test.js';

// What the `test` environment of an Ember app sets: the router keeps the URL
// to itself, and each test starts its own instance of the app in the test
// container of tests/index.html.
config.locationType = 'none';
setApplication(App.create({ ...config.APP, autoboot: false, rootElement: '#ember-testing' }));

// The result `npm test` (tests/run.mjs) waits for and prints.
const tests = [];
QUnit.on('testEnd', (test) => {
  tests.push({
    name: test.fullName.join(' > '),
    status: test.status,
    errors: test.errors.map((error) => error.message),
  });
});
QUnit.on('runEnd', (run) => {
  window.testRun = { status: run.status, counts: run.testCounts, tests };
});

start();
```

`tests/index.html` is the QUnit page, with the `#ember-testing` element the
tests render into. While `npm run dev` runs, the page is served at
`/tests/index.html`. `npm test` runs `tests/run.mjs`, which starts Vite, opens
that page in headless Chromium (Playwright), prints every test and exits 1
when a test fails. In `my-app`:

<!-- guide:run test cwd=../gxt-native/my-app -->

```sh
npx playwright install chromium
npm test
```

What the two addons need from the build, in `vite.config.mjs`:

- They are v2 addons, and their code calls the build-time macros of
  `@embroider/macros`. The second babel block runs that package's Babel
  plugins (`buildMacros()`) over them, and `optimizeDeps.exclude` keeps the
  dev server from pre-bundling them, which would skip that block.
- `appEmberSatisfiesMacro`, from `ember-source/vite`, comes before those
  plugins. `@ember/test-helpers` asks `appEmberSatisfies('>=6.12.1')` to
  choose between `renderComponent` and the `view:-outlet` API of older Ember
  versions. `@embroider/macros` answers from the app's dependency whose own
  name is `ember-source`; this package is installed under that name but is
  named `{{name}}`, so the answer would be no. The plugin answers with the
  Ember version of this package, `{{version}}`.

And what the preset does for them: a module of `@ember/test-helpers` that
imports `@ember/-internals/glimmer` gets a module with the one export it reads
from there, `renderSettled`; one that imports `@ember/template-compilation`
gets a `precompileTemplate` that compiles the template strings of
`@ember/test-helpers`, which reach the browser as strings, with the package's
runtime compiler (`@ember/template-compiler/runtime`). So a test page loads
the runtime compiler; the app's build does not.

The package checks run these two tests, with npm and with pnpm, on
`@ember/test-helpers` 5.8, `ember-qunit` 9.3 and `@embroider/macros` 1.21.
Not exercised: `render()` of a `precompileTemplate()` / `hbs` template with
the test as `this`, `pauseTest`, `setupOnerror`, test waiters, `ember-qunit`'s
test isolation validation, other test addons (`qunit-dom`, …), and tests
against a production build.

## Supported

Strict-mode apps (`.gjs` / `.gts`, `ember-strict-application-resolver`),
`@glimmer/component`, template-only components, helpers / modifiers
(including custom managers), `@tracked` / `@cached` / tracked collections,
services, routing / `LinkTo` / `{{outlet}}`, `renderComponent`, loose-mode
templates through `precompileTemplate()`, runtime compilation through
`@ember/template-compiler`.

The package checks exercise the starter app (npm and pnpm) and the
repository's modern reference app (`smoke-tests/modern-app/app`, npm) through
this package, with Vite 7. The loose-mode reference app is built against the
same dist with the same compiler flags, not through this package.

## Not supported

Refused loudly:

- Classic `@ember/component` `Component`, `<Input>`, `<Textarea>`: throw on use
  (use `@glimmer/component` / plain `<input>`).
- ember-cli / `@embroider/compat` builds: this package's addon main throws. A
  v1 addon needs such a build.
- `@embroider/vite`'s plugins in the same Vite config: the preset fails the
  build.
- Glimmer VM packages (`@glimmer/opcode-compiler`, `@glimmer/vm`,
  `@glimmer/node`, …) and the wire-format template compiler
  (`ember-template-compiler`): not shipped; the preset refuses the import and
  says why.
- A `@lifeart/gxt` without the exports this dist imports: the preset refuses
  to build.
- A production build with `esbuild: false` and no other minifier: the preset
  fails it instead of letting Vite write an unminified bundle.

No native implementation: `{{mount}}` (routeless engines), FastBoot / SSR,
`.hbs` template files.

Not exercised by the package checks: routable engines (`this.mount()` in the
router map; Ember's own test suite covers them on this build); v2 addons that
ship components (their templates are `precompileTemplate()` calls in
`node_modules`); v2 addons that use `@embroider/macros`, other than
`@ember/test-helpers`, `@ember/test-waiters` and `ember-qunit`; Vite 8
(outside the package's peer range); Yarn.

## Troubleshooting

The messages below start with `[{{name}}@{{version}}]` when the preset throws
them. `…` stands for a part that varies.

> … is in this build. … compiles templates with the gxt compiler and resolves Ember itself; remove @embroider/vite's ember() / templateTag() / hbs() / resolver().

The Vite config still has a plugin of `@embroider/vite`. Use the starter's
`vite.config.mjs`.

> … runs Ember on @lifeart/gxt (no Glimmer VM) and is consumed through Vite

ember-cli or `@embroider/compat` loaded the package as an addon. Build with
Vite and the preset.

> … is a Glimmer VM package; … runs Ember on @lifeart/gxt and ships no Glimmer VM.

The app or an addon imports a Glimmer VM package (`@glimmer/vm`,
`@glimmer/opcode-compiler`, …). There is no replacement.

> … is not shipped: …

The import is one of the entries the package leaves out
(`ember-template-compiler`, `@ember/template-compiler/lib/…`,
`@ember/-internals/glimmer`); the message gives the reason and, where there is
one, the module to use instead. Only `@ember/test-helpers` gets a module for
`@ember/-internals/glimmer` (see [Tests](#tests)).

> … publishes (its dist has no such entry).

The import names an `@ember/…` module that this build of Ember does not have.
Check the specifier.

> the installed @lifeart/gxt does not provide … export(s) this dist imports: …

Another version of `@lifeart/gxt` is installed in place of the one the package
depends on, for example through an `overrides` or `resolutions` entry. Remove
it and install again.

> … resolves to …, not to this package's @lifeart/gxt (…)

An alias or another plugin redirects `@lifeart/gxt`. Remove it.

> `esbuild: false` turns off Vite's default minifier, so this production build would not be minified. Set `build.minify` to 'terser' (and install `terser`), or to false to build without minification.

The Vite config has `esbuild: false` and leaves `build.minify` at its default.
Add `build: { minify: 'terser' }`, as in the starter's `vite.config.mjs`.

> The private OutletView API has been removed. Use `renderComponent` from `@ember/renderer` instead.

Thrown in the browser when a rendering test starts. `@ember/test-helpers` was
compiled without `appEmberSatisfiesMacro`, or with it after the plugins of
`buildMacros()`, and renders as it does on Ember versions before 6.12. Use
the second babel block of the starter's `vite.config.mjs`.

> … is not supported by the gxt-native build (documented legacy drop). …

Thrown in the browser when a classic component, `<Input>` or `<Textarea>` is
used. The message names the replacement.
