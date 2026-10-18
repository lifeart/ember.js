#!/usr/bin/env node
// Follows the guide of the gxt-native Ember package
// (scripts/gxt-native-package/README.md, shipped in the tarball) literally, from
// the checkout it runs in, so the guide cannot drift from what works:
//
//   1. every code block of the guide is accounted for: a `guide:file` block is
//      byte-identical to the file it shows (a file of the starter app, or of
//      the engine the guide adds to it: engine/ in this directory), a
//      `guide:run` block is run by this script exactly as written (bash, in
//      the directory the guide names), a `guide:serve` block is started
//      exactly as written and the app it serves is checked in headless
//      Chromium, a `guide:example` block is listed as not run; an `sh` block
//      without a marker fails the check;
//   2. the tarball the guide's build command packs holds that same guide and
//      that same starter app (starter/ in this directory);
//   3. the starter app, created, installed, built, served and tested by the
//      guide's commands outside the checkout, renders its route, updates
//      tracked state on a click and navigates to its second route — from the
//      production build and from the dev server, with npm; with pnpm, the
//      guide's commands create, install, build and test it, and its
//      production build passes the same browser check. Its tests are written
//      with @ember/test-helpers and ember-qunit: a rendering test and an
//      application test, both of which must have run and passed;
//   4. with the files of the guide's Engines section added to it, that app
//      builds, and `{{mount}}` renders the engine with its model, follows the
//      model and renders the engine again when its route is entered again —
//      from the production build and from the dev server, where the keyword's
//      module is served from the package (and is not served to the app
//      without those files);
//   5. the guide's commands add the type-check packages to that app (npm and
//      pnpm) and its `typecheck` script passes: the app's .ts and .gts files
//      and its Vite config, against the type declarations of the tarball.
//      The same script reports each of a set of deliberate type errors, in a
//      .ts file, in the template of a .gts file and in the Vite config, at its
//      line; without Glint, `tsc` reports those outside the .gts file. With
//      the check of declaration files on, those of the package have no error;
//   6. what the guide says is refused is refused, with the quoted message.
//
//   node smoke-tests/gxt-native-package/guide-check.mjs [--static] [--clean]
//     [--gxt <@lifeart/gxt tarball>] [--json <result file>]
//
//   --static  only the checks that run nothing (1, and the quoted messages)
//   --clean   remove the directory the guide builds into (../gxt-native) first;
//             without it an existing directory fails the guide's own `mkdir`
//   --gxt     the package was built against a @lifeart/gxt that is not the npm
//             release of its version (a local gxt build): install that tarball
//             for every @lifeart/gxt through an `overrides` entry. This is NOT
//             the guide (which installs gxt from npm) and is reported as such;
//             the pnpm commands are not run.
//
// Exit 0 = every check passed.
import { spawn, spawnSync } from 'node:child_process';
import {
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  readdirSync,
  realpathSync,
  rmSync,
  writeFileSync,
} from 'node:fs';
import { createRequire } from 'node:module';
import { tmpdir } from 'node:os';
import { dirname, join, relative, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const ROOT = resolve(HERE, '../..');
const TEMPLATES = join(ROOT, 'scripts/gxt-native-package');
const GUIDE = join(TEMPLATES, 'README.md');
const STARTER = join(HERE, 'starter');
// The files the guide's Engines section adds to the starter app or replaces
// in it, at their paths in the app.
const ENGINE = join(HERE, 'engine');
// Where the guide's commands build the tarball and create the app (the `cwd`
// of its blocks, relative to the checkout).
const TARBALL_DIR = '../gxt-native';
const APP_DIR = '../gxt-native/my-app';
const PNPM_APP_DIR = '../gxt-native/my-pnpm-app';
// Sources of the messages the guide quotes.
const MESSAGE_SOURCES = [
  join(TEMPLATES, 'vite.mjs'),
  join(TEMPLATES, 'addon-main.cjs'),
  join(ROOT, 'scripts/build-gxt-native-package.mjs'),
  join(ROOT, 'packages/@ember/-internals/gxt-backend/native/not-implemented.ts'),
  join(ROOT, 'packages/@ember/-internals/gxt-backend/native/setup-registry.ts'),
];
// The modules of the starter's rendering test (tests/counter-test.gjs) and
// application test (tests/navigation-test.js).
const TEST_MODULES = ['Counter', 'Navigation'];
// The packages the guide's type-check commands add to the app.
const TYPECHECK_PACKAGES = ['typescript', '@glint/ember-tsc'];
// Files with deliberate type errors, written into an app that type checks (a
// file the app has, the Vite config, gets the lines appended): a line that
// ends in `// error` (`{{! error }}` in a template) must be reported, and no
// other line. Each `const … : <type>` line reads a member
// whose type comes from the named module of the package: it is an error only
// while that module has its types (a module without types is `any`, which is
// assignable to anything). The last three read types the package's
// declarations import from its dependencies: backburner.js (the timer),
// @types/rsvp (the promise), @simple-dom/interface (the element).
const TYPE_ERRORS = {
  'app/type-errors.ts': `import Component from '@glimmer/component';
import ApplicationInstance from '@ember/application/instance';
import Route from '@ember/routing/route';
import EmberRouter from '@ember/routing/router';
import { later } from '@ember/runloop';
import Service, { service } from '@ember/service';
import { cached } from '@glimmer/tracking';
import { emberGxtNative } from 'ember-source/vite';
import type ClicksService from './services/clicks.ts';

class Probe extends Component<{ Args: { name: string } }> {
  @service declare clicks: ClicksService;

  @cached
  get total(): number {
    return this.clicks.total;
  }
}

export const route: number = ({} as Route).routeName; // error
export const router: number = ({} as EmberRouter).rootURL; // error
export const destroyed: number = ({} as Service).isDestroyed; // error
export const arg: number = ({} as Probe).args.name; // error
export const total: string = ({} as Probe).total; // error
export const decorator: number = cached; // error
export const plugins: number = emberGxtNative(); // error
emberGxtNative({ mode: 'test' }); // error
export const timer: boolean = later(() => {}, 10); // error
export const visit: number = ({} as ApplicationInstance).visit('/'); // error
export const root: string = ({} as ApplicationInstance).rootElement; // error
`,
  'app/components/type-errors.gts': `import Component from '@glimmer/component';
import { fn } from '@ember/helper';
import { on } from '@ember/modifier';
import { LinkTo } from '@ember/routing';
import Greeting from './greeting.gts';

interface TypeErrorsSignature {
  Args: { count: number };
  Blocks: { default: [label: string] };
}

export default class TypeErrors extends Component<TypeErrorsSignature> {
  add = (amount: number): number => this.args.count + amount;

  <template>
    <Greeting @name="Ember" />
    <Greeting @name={{@count}} /> {{! error }}
    <Greeting /> {{! error }}
    {{this.missing}} {{! error }}
    {{@count.length}} {{! error }}
    <button type="button" {{on "click" (fn this.add 1)}}>Add</button>
    <button type="button" {{on "click" (fn this.add "one")}}>Add</button> {{! error }}
    <LinkTo @route="about">About</LinkTo>
    <LinkTo @rout="about">About</LinkTo> {{! error }}
    {{yield "label"}}
    {{yield @count}} {{! error }}
    {{outlet}}
  </template>
}
`,
  'vite.config.mjs': `emberGxtNative({ mode: 'test' }); // error
`,
};

const argv = process.argv.slice(2);
const flag = (name) => argv.includes(name);
const opt = (name) => {
  const i = argv.indexOf(name);
  return i >= 0 ? argv[i + 1] : null;
};
const STATIC_ONLY = flag('--static');
const GXT_TGZ = opt('--gxt') && resolve(opt('--gxt'));
const JSON_OUT = opt('--json') && resolve(opt('--json'));

const log = (msg) => process.stdout.write(`[guide-check] ${msg}\n`);
const checks = [];
function check(name, ok, detail = '') {
  checks.push({ name, ok, detail });
  log(`${ok ? 'PASS' : 'FAIL'} ${name}${detail ? ` — ${detail}` : ''}`);
  return ok;
}
function finish() {
  const failed = checks.filter((c) => !c.ok);
  log(`${checks.length - failed.length}/${checks.length} guide checks passed`);
  if (JSON_OUT) writeFileSync(JSON_OUT, JSON.stringify({ checks }, null, 2) + '\n');
  process.exit(failed.length ? 1 : 0);
}
// A step the rest depends on did not work: report what was checked and stop.
function abort(msg) {
  check(msg, false);
  finish();
}

// ---------------------------------------------------------------- the guide's blocks
const MARKER = /^<!-- guide:(file|run|serve|example) ([^\n]*?) ?-->$/;

// Every fenced code block of a markdown text, with the `guide:` marker comment
// that precedes it (blank lines between the two allowed), if any.
function blocksOf(markdown, label) {
  const lines = markdown.split('\n');
  const blocks = [];
  let marker = null;
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i];
    const m = MARKER.exec(line);
    if (m) {
      if (marker) throw new Error(`${label}:${i + 1}: marker without a code block before it`);
      marker = { kind: m[1], arg: m[2].trim(), line: i + 1 };
      continue;
    }
    const fence = /^(```+)(\w*)$/.exec(line);
    if (fence) {
      const end = lines.indexOf(fence[1], i + 1);
      if (end < 0) throw new Error(`${label}:${i + 1}: unclosed code block`);
      blocks.push({
        lang: fence[2],
        code: lines.slice(i + 1, end).join('\n') + '\n',
        line: i + 1,
        marker,
      });
      marker = null;
      i = end;
      continue;
    }
    if (marker && line.trim() !== '') {
      throw new Error(`${label}:${marker.line}: marker is not followed by a code block`);
    }
  }
  if (marker) throw new Error(`${label}:${marker.line}: marker is not followed by a code block`);
  return blocks;
}

// `cwd=<dir>` of a run / serve marker → { id, cwd }
function runTarget(block) {
  const m = /^(\S+) cwd=(\S+)$/.exec(block.marker.arg);
  if (!m) throw new Error(`guide:${block.marker.line}: expected \`<id> cwd=<dir>\``);
  return { id: m[1], cwd: m[2] };
}

const guide = readFileSync(GUIDE, 'utf8');
const blocks = blocksOf(guide, 'README.md');
const marked = (kind) => blocks.filter((b) => b.marker?.kind === kind);
const byId = new Map();
for (const block of [...marked('run'), ...marked('serve')]) {
  const { id, cwd } = runTarget(block);
  if (byId.has(id)) throw new Error(`guide: two blocks are named ${id}`);
  byId.set(id, { ...block, id, cwd });
}
function guideBlock(id, kind, cwd) {
  const block = byId.get(id);
  if (!block || block.marker.kind !== kind) {
    throw new Error(`the guide has no \`guide:${kind} ${id}\` block`);
  }
  if (block.cwd !== cwd) {
    throw new Error(`guide block ${id} runs in ${block.cwd}; this check expects ${cwd}`);
  }
  return block;
}

{
  const unmarked = blocks.filter((b) => b.lang === 'sh' && !b.marker);
  check(
    'guide: every `sh` block is run, served or listed as an example',
    unmarked.length === 0,
    unmarked.length
      ? `no marker: line ${unmarked.map((b) => b.line).join(', ')}`
      : `${marked('run').length} run, ${marked('serve').length} served, ${marked('example').length} example`
  );
  for (const block of marked('example')) {
    log(
      `NOT RUN (guide:example, ${block.marker.arg}): ${block.code.trim().split('\n').join(' ; ')}`
    );
  }
  // What scripts/build-gxt-native-package.mjs replaces in the guide it ships:
  // a checked block that held one would differ from the file it shows (a
  // template's own `{{yield}}` or `{{mount}}` is not one).
  const placeholders = blocks.filter(
    (b) => b.marker && /\{\{(name|version|gxtVersion)\}\}/.test(b.code)
  );
  check(
    'guide: no package placeholder inside a checked block',
    placeholders.length === 0,
    placeholders.map((b) => `line ${b.line}`).join(', ')
  );
  const files = marked('file');
  const different = files.filter((b) => {
    const file = join(HERE, b.marker.arg);
    return !existsSync(file) || readFileSync(file, 'utf8') !== b.code;
  });
  check(
    'guide: the file blocks are byte-identical to the files they show',
    files.length > 0 && different.length === 0,
    different.length
      ? `differs: ${different.map((b) => b.marker.arg).join(', ')}`
      : files.map((b) => b.marker.arg).join(', ')
  );
  const engineFiles = filesUnder(ENGINE);
  const shown = files
    .map((b) => b.marker.arg)
    .filter((arg) => arg.startsWith('engine/'))
    .map((arg) => arg.slice('engine/'.length))
    .sort();
  check(
    'guide: its Engines section shows every file the engine check adds to the starter app',
    engineFiles.length > 0 && JSON.stringify(shown) === JSON.stringify(engineFiles),
    `shown: ${shown.join(', ')}; added: ${engineFiles.join(', ')}`
  );
}

// The messages the guide quotes (`> …` lines; `…` stands for a part that
// varies) are the ones the code throws: each fixed part is in a source file.
{
  const sources = MESSAGE_SOURCES.map((f) => readFileSync(f, 'utf8')).join('\n');
  const quoted = guide
    .split('\n')
    .filter((l) => l.startsWith('> '))
    .map((l) => l.slice(2));
  const unknown = quoted.filter((message) =>
    message
      .split('…')
      .map((part) => part.trim())
      .some((part) => part !== '' && !sources.includes(part))
  );
  check(
    'guide: every quoted message is one the package throws',
    quoted.length > 0 && unknown.length === 0,
    unknown.length ? `not in the sources: ${unknown.join(' | ')}` : `${quoted.length} messages`
  );
}

if (STATIC_ONLY) finish();

// ---------------------------------------------------------------- running the guide
function runBlock(id, cwd) {
  const block = guideBlock(id, 'run', cwd);
  const dir = resolve(ROOT, cwd);
  log(`RUN ${id} (in ${dir}):\n${block.code.trimEnd()}`);
  const t0 = Date.now();
  const r = spawnSync('bash', ['-euo', 'pipefail', '-c', block.code], {
    cwd: dir,
    stdio: 'inherit',
    timeout: 900_000,
  });
  const ok = !r.error && r.status === 0;
  check(
    `guide commands: ${id}`,
    ok,
    `${r.error ? String(r.error) : `exit ${r.status ?? r.signal}`} in ${((Date.now() - t0) / 1000).toFixed(1)}s`
  );
  return ok;
}

const ANSI = /\u001b\[[0-9;]*m/g;

// Start a `guide:serve` block exactly as written and hand the URL Vite prints
// to `use`; the server (and everything it started) is stopped afterwards.
function serveBlock(id, cwd, use) {
  const block = guideBlock(id, 'serve', cwd);
  return serve(`guide commands: ${id}`, block.code, resolve(ROOT, cwd), use);
}

async function serve(id, script, dir, use) {
  log(`SERVE ${id} (in ${dir}): ${script.trim()}`);
  const server = spawn('bash', ['-euo', 'pipefail', '-c', script], {
    cwd: dir,
    stdio: ['ignore', 'pipe', 'pipe'],
    detached: true,
  });
  let output = '';
  server.stdout.on('data', (d) => (output += d));
  server.stderr.on('data', (d) => (output += d));
  const exited = new Promise((done) => server.once('exit', done));
  try {
    const deadline = Date.now() + 60_000;
    let url = null;
    while (url === null && Date.now() < deadline && server.exitCode === null) {
      url = /Local:\s+(http:\/\/\S+)/.exec(output.replace(ANSI, ''))?.[1] ?? null;
      if (url === null) await new Promise((r) => setTimeout(r, 200));
    }
    if (url === null) {
      check(`${id} prints the URL it serves`, false, output.slice(-2000));
      return;
    }
    check(`${id} prints the URL it serves`, true, url);
    await use(url);
  } finally {
    if (server.exitCode === null) {
      process.kill(-server.pid, 'SIGTERM');
      await exited;
    }
    log(`${id} output:\n${output.replace(ANSI, '').trimEnd()}`);
  }
}

// The starter app in a browser: its route renders (a .gts component, a .gjs
// component with @tracked state), a click updates tracked state, navigation to
// the second route works and shows what the service (a .ts file) counted.
// `engine`: the app has the files of the guide's Engines section, so its index
// route also mounts an engine. `scriptsFrom` / `scriptOnce` / `scriptNever`:
// what the page's script URLs must (not) hold.
async function checkApp(
  label,
  url,
  { engine = false, scriptsFrom = null, scriptOnce = null, scriptNever = null, testPage = null } = {}
) {
  // The checkout's own Playwright (the static checks need none).
  const { chromium } = await import('playwright');
  const browser = await chromium.launch();
  const errors = [];
  const consoleErrors = [];
  const scripts = [];
  const results = [];
  const record = (name, ok, detail) => results.push({ name, ok, detail });
  try {
    const page = await browser.newPage();
    page.on('pageerror', (e) => errors.push(String(e.stack || e.message).slice(0, 1500)));
    page.on('console', (m) => {
      if (m.type() === 'error') consoleErrors.push(m.text().slice(0, 500));
    });
    page.on('response', (r) => {
      if (r.request().resourceType() === 'script') scripts.push(r.url());
    });
    const text = (sel) =>
      page.evaluate((s) => document.querySelector(s)?.textContent.trim() ?? null, sel);
    const waitText = async (name, sel, expected, timeout = 5000) => {
      let ok = true;
      try {
        await page.waitForFunction(
          ([s, e]) => document.querySelector(s)?.textContent.trim() === e,
          [sel, expected],
          { timeout }
        );
      } catch (error) {
        if (error.name !== 'TimeoutError') throw error;
        ok = false;
      }
      record(
        name,
        ok,
        ok
          ? `${sel} = "${expected}"`
          : `${sel}: expected "${expected}", got ${JSON.stringify(await text(sel))}`
      );
      return ok;
    };

    await page.goto(url, { waitUntil: 'load' });
    if (
      await waitText(
        'the index route renders (greeting.gts)',
        '[data-test-greeting]',
        'Hello, EMBER!',
        20000
      )
    ) {
      await waitText(
        'the counter renders (counter.gjs, @tracked)',
        '[data-test-count]',
        'Count: 0'
      );
      if (engine) {
        await waitText(
          "{{mount}} renders the engine's application template with the model",
          '[data-test-chat]',
          'Chat with Zoey'
        );
        await page.click('[data-test-rename]');
        await waitText(
          'the mounted engine follows the model',
          '[data-test-chat]',
          'Chat with Tomster'
        );
      }
      await page.click('[data-test-increment]');
      await page.click('[data-test-increment]');
      await waitText('a click updates tracked state ({{on}})', '[data-test-count]', 'Count: 2');
      await page.click('[data-test-link-about]');
      await waitText(
        'navigation to the second route (its model reads the clicks service, a .ts file)',
        '[data-test-about]',
        'Clicks so far: 2'
      );
      record('the URL follows the route', new URL(page.url()).pathname === '/about', page.url());
      record('the index route is torn down', (await page.$('[data-test-greeting]')) === null, '');
      if (engine) {
        record(
          'the mounted engine is torn down with its route',
          (await page.$('[data-test-chat]')) === null,
          ''
        );
      }
      await page.click('[data-test-link-index]');
      await waitText('navigation back to the index route', '[data-test-count]', 'Count: 0');
      if (engine) {
        await waitText(
          'the engine is mounted again when its route is entered again',
          '[data-test-chat]',
          'Chat with Zoey'
        );
      }
    }
    record('no uncaught page errors', errors.length === 0, errors[0]?.split('\n')[0] ?? '');
    if (scriptsFrom) {
      const from = scripts.filter((u) => u.includes(scriptsFrom.include));
      const not = scripts.filter((u) => u.includes(scriptsFrom.exclude));
      record(
        scriptsFrom.name,
        from.length > 0 && not.length === 0,
        `${from.length} / ${not.length}`
      );
    }
    // A file served under one URL is one module instance.
    const urlsOf = (path) => [...new Set(scripts.filter((u) => new URL(u).pathname.endsWith(path)))];
    if (scriptOnce) {
      const urls = urlsOf(scriptOnce.path);
      record(scriptOnce.name, urls.length === 1, urls.join(', ') || `${scriptOnce.path} not served`);
    }
    if (scriptNever) {
      const urls = urlsOf(scriptNever.path);
      record(scriptNever.name, urls.length === 0, urls.join(', '));
    }
    if (testPage) {
      // The QUnit page the guide says the dev server serves; tests/index.js
      // leaves the run's result in `window.testRun`.
      await page.goto(new URL(testPage, url).href, { waitUntil: 'load' });
      const run = await (
        await page.waitForFunction(() => window.testRun, null, { timeout: 60_000 })
      ).jsonValue();
      const passed = (module) =>
        run.tests.some((t) => t.name.startsWith(`${module} > `) && t.status === 'passed');
      record(
        `the rendering test and the application test pass at /${testPage}`,
        run.status === 'passed' && TEST_MODULES.every(passed) && errors.length === 0,
        JSON.stringify(run)
      );
    }
  } finally {
    await browser.close();
  }
  for (const error of errors) log(`${label}: page error: ${error}`);
  for (const error of consoleErrors) log(`${label}: console error: ${error}`);
  const failed = results.filter((r) => !r.ok);
  for (const r of results)
    log(`  ${r.ok ? 'ok' : 'NOT OK'} ${label}: ${r.name}${r.detail ? ` — ${r.detail}` : ''}`);
  check(
    `${label}: the starter app renders, updates and navigates${engine ? ', and mounts the engine' : ''}`,
    results.length > 1 && failed.length === 0,
    failed.length
      ? failed.map((r) => `${r.name} (${r.detail})`).join('; ')
      : `${results.length}/${results.length}`
  );
}

function filesUnder(dir, base = dir, acc = []) {
  for (const entry of readdirSync(dir, { withFileTypes: true })) {
    const full = join(dir, entry.name);
    if (entry.isDirectory()) filesUnder(full, base, acc);
    else acc.push(relative(base, full));
  }
  return acc.sort();
}

const tarballDir = resolve(ROOT, TARBALL_DIR);
const appDir = resolve(ROOT, APP_DIR);
{
  // The guide's commands create and fill these directories: never the
  // checkout itself or a directory inside it.
  const root = realpathSync(ROOT);
  const parent = realpathSync(dirname(tarballDir));
  if (parent === root || parent.startsWith(root + '/')) {
    throw new Error(`${tarballDir} is inside the checkout`);
  }
}
if (flag('--clean')) rmSync(tarballDir, { recursive: true, force: true });

// 1. Get the package.
if (!runBlock('package', '.')) abort('the guide built no package');
const tarballs = existsSync(tarballDir)
  ? readdirSync(tarballDir).filter((f) => /^ember-source-gxt-native-.*\.tgz$/.test(f))
  : [];
if (
  !check(
    `the guide's build packs one tarball into ${TARBALL_DIR}`,
    tarballs.length === 1,
    tarballs.join(', ')
  )
) {
  finish();
}

// 2. The tarball holds this guide and this starter app.
{
  const unpacked = mkdtempSync(join(tmpdir(), 'gxt-native-guide-'));
  try {
    const r = spawnSync('tar', ['-xzf', join(tarballDir, tarballs[0]), '-C', unpacked], {
      encoding: 'utf8',
    });
    if (r.status !== 0) throw new Error(`tar failed: ${r.stderr}`);
    const shipped = blocksOf(
      readFileSync(join(unpacked, 'package/README.md'), 'utf8'),
      'package/README.md'
    );
    const same =
      shipped.length === blocks.length &&
      shipped.every(
        (b, i) =>
          b.marker?.kind === blocks[i].marker?.kind &&
          b.marker?.arg === blocks[i].marker?.arg &&
          (!b.marker || b.code === blocks[i].code)
      );
    check(
      'tarball: its README.md is this guide (same checked blocks)',
      same,
      `${shipped.length} code blocks`
    );
    const mine = filesUnder(STARTER);
    const theirs = existsSync(join(unpacked, 'package/starter'))
      ? filesUnder(join(unpacked, 'package/starter'))
      : [];
    const differing = [...new Set([...mine, ...theirs])].filter(
      (f) =>
        !mine.includes(f) ||
        !theirs.includes(f) ||
        !readFileSync(join(STARTER, f)).equals(readFileSync(join(unpacked, 'package/starter', f)))
    );
    check(
      'tarball: starter/ is the starter app of this directory, file for file',
      mine.length > 0 && differing.length === 0,
      differing.length ? `differs: ${differing.join(', ')}` : `${mine.length} files`
    );
  } finally {
    rmSync(unpacked, { recursive: true, force: true });
  }
}

// 3. A new app.
if (!runBlock('new-app', TARBALL_DIR)) abort('the guide created no app');
{
  const created = filesUnder(appDir).filter((f) => f !== 'ember-source-gxt-native.tgz');
  const expected = filesUnder(STARTER);
  check(
    'new app: the directory holds the starter files and the tarball',
    JSON.stringify(created) === JSON.stringify(expected) &&
      existsSync(join(appDir, 'ember-source-gxt-native.tgz')),
    `${created.length} files`
  );
}
if (GXT_TGZ) {
  // Not the guide: the package pins a gxt version whose npm release is not the
  // build it was made with.
  const manifestPath = join(appDir, 'package.json');
  const manifest = JSON.parse(readFileSync(manifestPath, 'utf8'));
  manifest.dependencies['@lifeart/gxt'] = `file:${GXT_TGZ}`;
  manifest.overrides = { ...manifest.overrides, '@lifeart/gxt': '$@lifeart/gxt' };
  writeFileSync(manifestPath, JSON.stringify(manifest, null, 2) + '\n');
  log(
    `NOT THE GUIDE: the app lists @lifeart/gxt from ${GXT_TGZ} and pins it with an \`overrides\` entry (--gxt)`
  );
}
if (!runBlock('install-build', APP_DIR)) abort('the guide installed or built no app');

const nm = join(appDir, 'node_modules');
const readJson = (file) => JSON.parse(readFileSync(file, 'utf8'));
const installed = readJson(join(nm, 'ember-source/package.json'));
check(
  'install: the package is installed as `ember-source`',
  installed.name === 'ember-source-gxt-native',
  `${installed.name}@${installed.version}`
);
const lock = readJson(join(appDir, 'package-lock.json')).packages;
const lockedAs = (name) =>
  Object.keys(lock).filter(
    (key) => key === `node_modules/${name}` || key.endsWith(`/node_modules/${name}`)
  );
{
  const gxt = lockedAs('@lifeart/gxt');
  const pinned = installed.dependencies['@lifeart/gxt'];
  const entry = lock[gxt[0]] ?? {};
  const fromNpm = String(entry.resolved).startsWith('https://registry.npmjs.org/');
  const direct = readJson(join(appDir, 'package.json'));
  const listed = '@lifeart/gxt' in { ...direct.dependencies, ...direct.devDependencies };
  check(
    'install: one @lifeart/gxt, the version the package pins' +
      (GXT_TGZ ? ' (from the --gxt tarball)' : ', from npm; the app does not list it'),
    gxt.length === 1 && entry.version === pinned && (GXT_TGZ ? true : fromNpm && !listed),
    `${gxt.join(', ')} @ ${entry.version} (pinned ${pinned}) from ${entry.resolved}`
  );
  const typescript = lockedAs('typescript');
  check(
    'install: no `typescript` package (the app has .ts and .gts files and does not need it)',
    typescript.length === 0,
    typescript.join(', ') || 'none installed'
  );
  log(
    `installed versions: ${Object.keys({ ...direct.dependencies, ...direct.devDependencies })
      .map((name) => `${name}@${lock[`node_modules/${name}`]?.version}`)
      .join(', ')}; node ${process.version}`
  );
}
check('build: `npm run build` wrote dist/index.html', existsSync(join(appDir, 'dist/index.html')));

// The module a compiled template that writes `{{mount}}` imports the keyword
// from, as the dev server serves it: the dist entry the package's contract
// names.
const mountModule = `/ember-source/dist/dev/packages/${
  readJson(join(nm, 'ember-source/dist/gxt-native-contract.json')).compilerOptions.mountRuntime
    .import
}.js`;
const fromDistDev = {
  name: 'Ember is served from the package dist/dev',
  include: '/ember-source/dist/dev/',
  exclude: '/ember-source/dist/prod/',
};

await serveBlock('preview', APP_DIR, (url) => checkApp('production build', url));
await serveBlock('dev', APP_DIR, (url) =>
  checkApp('dev server', url, {
    scriptsFrom: fromDistDev,
    scriptNever: {
      name: 'the `{{mount}}` keyword module is not served (no template writes the keyword)',
      path: mountModule,
    },
    testPage: 'tests/index.html',
  })
);

// 4. Tests.
runBlock('test', APP_DIR);

// 5. An engine: the files of the guide's Engines section in the app, which
// is built and served by the guide's own commands for the app.
{
  const files = filesUnder(ENGINE).map((file) => {
    const path = join(appDir, file);
    return { file, path, original: existsSync(path) ? readFileSync(path) : null };
  });
  for (const { file, path } of files) {
    mkdirSync(dirname(path), { recursive: true });
    writeFileSync(path, readFileSync(join(ENGINE, file)));
  }
  log(
    `engine: ${files.map(({ file, original }) => `${file} (${original === null ? 'new' : 'replaced'})`).join(', ')}`
  );
  try {
    const r = spawnSync('npm', ['run', 'build'], { cwd: appDir, stdio: 'inherit', timeout: 300_000 });
    if (
      check(
        'engine: `npm run build` builds the app with the engine',
        !r.error && r.status === 0,
        `exit ${r.error ? String(r.error) : (r.status ?? r.signal)}`
      )
    ) {
      await serve(
        'engine: npm run preview',
        guideBlock('preview', 'serve', APP_DIR).code,
        appDir,
        (url) => checkApp('engine, production build', url, { engine: true })
      );
    }
    await serve('engine: npm run dev', guideBlock('dev', 'serve', APP_DIR).code, appDir, (url) =>
      checkApp('engine, dev server', url, {
        engine: true,
        scriptsFrom: fromDistDev,
        scriptOnce: {
          name: 'the `{{mount}}` keyword module is served once, from the package dist/dev',
          path: mountModule,
        },
      })
    );
  } finally {
    // The app as the guide's commands made it, for the steps below.
    for (const { path, original } of files) {
      if (original === null) rmSync(path, { force: true });
      else writeFileSync(path, original);
    }
    rmSync(join(appDir, 'app/engines'), { recursive: true, force: true });
  }
  const left = filesUnder(join(appDir, 'app'));
  check(
    'engine: the app is the starter app again',
    JSON.stringify(left) === JSON.stringify(filesUnder(join(STARTER, 'app'))) &&
      left.every((f) => readFileSync(join(appDir, 'app', f)).equals(readFileSync(join(STARTER, 'app', f)))),
    `${left.length} files in app/`
  );
}

// 6. Type checking.
// `file(line,column): error TS…: message` lines of a tsc run, as `file:line`.
const DIAGNOSTIC = /^(\S.*?)\((\d+),\d+\): error (TS\d+): (.*)$/;
function diagnosticsOf(output) {
  return output
    .replace(ANSI, '')
    .split('\n')
    .map((line) => DIAGNOSTIC.exec(line))
    .filter(Boolean)
    .map(([, file, line, code, message]) => ({ at: `${file}:${line}`, code, message }));
}
// Runs a type-check command in an app that holds the TYPE_ERRORS files with
// one of `extensions`: it must fail, with a diagnostic on each line marked as
// an error and on no other.
function typeErrorsAreReported(name, dir, command, args, extensions) {
  const files = Object.entries(TYPE_ERRORS)
    .filter(([file]) => extensions.some((extension) => file.endsWith(extension)))
    .map(([file, source]) => {
      const path = join(dir, file);
      const original = existsSync(path) ? readFileSync(path, 'utf8') : null;
      return { file, path, original, content: (original ?? '') + source };
    });
  const expected = files
    .flatMap(({ file, content }) =>
      content
        .split('\n')
        .map((line, i) => (/(\/\/ error|\{\{! error \}\})$/.test(line) ? `${file}:${i + 1}` : null))
        .filter(Boolean)
    )
    .sort();
  for (const { path, content } of files) {
    mkdirSync(dirname(path), { recursive: true });
    writeFileSync(path, content);
  }
  try {
    const r = spawnSync(command, args, { cwd: dir, encoding: 'utf8', timeout: 300_000 });
    const output = `${r.stdout}${r.stderr}`;
    const diagnostics = diagnosticsOf(output);
    const reported = [...new Set(diagnostics.map((d) => d.at))].sort();
    const ok = !r.error && r.status !== 0 && JSON.stringify(reported) === JSON.stringify(expected);
    check(
      name,
      ok,
      ok
        ? diagnostics.map((d) => `${d.at} ${d.code}`).join(', ')
        : `exit ${r.error ? String(r.error) : (r.status ?? r.signal)}; expected ${expected.join(', ')}; got:\n${output.trim().slice(-6000)}`
    );
  } finally {
    for (const { path, original } of files) {
      if (original === null) rmSync(path, { force: true });
      else writeFileSync(path, original);
    }
  }
}
// MB of a directory, as `du` counts it.
function megabytes(dir) {
  const r = spawnSync('du', ['-sk', dir], { encoding: 'utf8' });
  if (r.status !== 0) throw new Error(`du -sk ${dir} failed: ${r.stderr}`);
  return Number(r.stdout.split('\t')[0]) / 1024;
}
// The packages of a lockfile that are in node_modules (an optional package for
// another platform is in the lockfile only).
const installedCount = (packages) =>
  Object.keys(packages).filter((key) => key !== '' && existsSync(join(appDir, key))).length;
{
  const sizeBefore = megabytes(nm);
  const packagesBefore = installedCount(lock);
  if (runBlock('typecheck', APP_DIR)) {
    const lockAfter = readJson(join(appDir, 'package-lock.json')).packages;
    const versions = TYPECHECK_PACKAGES.map(
      (name) => `${name}@${lockAfter[`node_modules/${name}`]?.version}`
    );
    const manifest = readJson(join(appDir, 'package.json'));
    check(
      'type check: the guide installs the type-check packages as devDependencies of the app',
      TYPECHECK_PACKAGES.every(
        (name) => name in manifest.devDependencies && lockAfter[`node_modules/${name}`]
      ),
      `${versions.join(', ')}; ${installedCount(lockAfter) - packagesBefore} more packages (${packagesBefore} before), ` +
        `${(megabytes(nm) - sizeBefore).toFixed(0)} MB more in node_modules (${sizeBefore.toFixed(0)} MB before)`
    );
    // Not the guide: the compiler without Glint sees the .ts files (and the
    // Vite config), not the .gts files.
    {
      const r = spawnSync(join(nm, '.bin/tsc'), ['--noEmit'], {
        cwd: appDir,
        encoding: 'utf8',
        timeout: 300_000,
      });
      check(
        'type check: `tsc --noEmit` (no Glint: the .ts files and the Vite config) passes',
        r.status === 0,
        `exit ${r.status ?? r.signal}${r.status === 0 ? '' : `:\n${`${r.stdout}${r.stderr}`.trim().slice(-6000)}`}`
      );
    }
    typeErrorsAreReported(
      'type check: `npm run typecheck` reports each deliberate type error of a .ts file, of a .gts template and of the Vite config, and nothing else',
      appDir,
      'npm',
      ['run', 'typecheck'],
      ['.ts', '.gts', '.mjs']
    );
    typeErrorsAreReported(
      'type check: `tsc --noEmit` reports each deliberate type error of the .ts file and of the Vite config',
      appDir,
      join(nm, '.bin/tsc'),
      ['--noEmit'],
      ['.ts', '.mjs']
    );
    // Not the guide: Ember apps skip the check of declaration files
    // (`skipLibCheck`, from @ember/app-tsconfig). With that check on, the
    // declaration files of the package have no error; those of other packages
    // do (they need type packages the app does not install).
    {
      const r = spawnSync(join(nm, '.bin/tsc'), ['--noEmit', '--skipLibCheck', 'false'], {
        cwd: appDir,
        encoding: 'utf8',
        timeout: 300_000,
      });
      const output = `${r.stdout}${r.stderr}`;
      const diagnostics = diagnosticsOf(output);
      const own = diagnostics.filter((d) => d.at.startsWith('node_modules/ember-source/'));
      const perPackage = new Map();
      for (const { at } of diagnostics) {
        const name = /^node_modules\/((?:@[^/]+\/)?[^/]+)\//.exec(at)?.[1] ?? at;
        perPackage.set(name, (perPackage.get(name) ?? 0) + 1);
      }
      check(
        'type check: with `skipLibCheck` off, the declaration files of the package have no error',
        !r.error && own.length === 0 && (r.status === 0 || diagnostics.length > 0),
        own.length > 0
          ? own.map((d) => `${d.at} ${d.code} ${d.message}`).join('\n')
          : diagnostics.length > 0
            ? `${diagnostics.length} errors, in declaration files of ${[...perPackage].map(([name, count]) => `${name} (${count})`).join(', ')}`
            : `exit ${r.error ? String(r.error) : (r.status ?? r.signal)}: ${output.trim().slice(-2000)}`
      );
    }
    // Not the guide: with the type-check packages installed (`typescript` is
    // an optional peer of @lifeart/gxt), the app builds and its tests pass as
    // before.
    {
      const r = spawnSync('bash', ['-euo', 'pipefail', '-c', 'npm run build && npm test'], {
        cwd: appDir,
        stdio: 'inherit',
        timeout: 600_000,
      });
      check(
        'type check: with the type-check packages installed, `npm run build` and `npm test` still pass',
        !r.error && r.status === 0,
        `exit ${r.error ? String(r.error) : (r.status ?? r.signal)}`
      );
    }
  }
}

// 7. What the guide says is refused.
{
  const requireFromApp = createRequire(join(appDir, 'package.json'));
  let message = null;
  try {
    // As ember-cli and @embroider/compat load an addon: its `main` file.
    requireFromApp(join(nm, 'ember-source', installed.main));
  } catch (error) {
    message = error.message;
  }
  check(
    'refused: loading the package as an ember-cli addon throws',
    message !== null && message.includes('ember-cli and @embroider/compat builds'),
    String(message).slice(0, 160)
  );

  // A build of the app with a changed copy of its Vite config must fail with
  // `message`.
  const refusedBuild = (name, configSource, message) => {
    const config = join(appDir, 'vite.guide-check.config.mjs');
    const outDir = join(appDir, 'dist-guide-check');
    writeFileSync(config, configSource);
    try {
      const r = spawnSync(
        join(nm, '.bin/vite'),
        ['build', '--config', config, '--outDir', outDir],
        {
          cwd: appDir,
          encoding: 'utf8',
          timeout: 120_000,
        }
      );
      const out = `${r.stdout}${r.stderr}`.replace(ANSI, '');
      const line = out.split('\n').find((l) => l.includes(`[${installed.name}@`)) ?? out.trim();
      check(
        name,
        r.status !== 0 && out.includes(message),
        `exit ${r.status ?? r.signal}: ${line.trim().slice(0, 200)}`
      );
    } finally {
      rmSync(config, { force: true });
      rmSync(outDir, { recursive: true, force: true });
    }
  };
  refusedBuild(
    "refused: a build that also has @embroider/vite's plugins fails",
    `import base from './vite.config.mjs';\n` +
      `// The name of @embroider/vite's resolver() plugin.\n` +
      `export default { ...base, plugins: [...base.plugins, { name: 'embroider-resolver' }] };\n`,
    "remove @embroider/vite's ember() / templateTag() / hbs() / resolver()"
  );
  refusedBuild(
    'refused: `@ember/-internals/glimmer` imported by the app (only @ember/test-helpers gets a module for it)',
    `import base from './vite.config.mjs';\n` +
      `const imports = {\n` +
      `  name: 'guide-check-import',\n` +
      `  enforce: 'pre',\n` +
      `  transform(code, id) {\n` +
      `    if (id.endsWith('/app/main.js')) return \`import '@ember/-internals/glimmer';\\n\${code}\`;\n` +
      `  },\n` +
      `};\n` +
      `export default { ...base, plugins: [...base.plugins, imports] };\n`,
    '`@ember/-internals/glimmer` is not shipped'
  );
  refusedBuild(
    'refused: a production build that `esbuild: false` would leave unminified fails',
    `import base from './vite.config.mjs';\n` +
      `const { build, ...config } = base;\n` +
      `export default config;\n`,
    'this production build would not be minified'
  );
}

// 8. The same app with pnpm.
if (GXT_TGZ) {
  log('NOT RUN: the pnpm commands of the guide (--gxt)');
} else if (runBlock('pnpm', TARBALL_DIR)) {
  const pnpmApp = resolve(ROOT, PNPM_APP_DIR);
  const viaPnpm = realpathSync(join(pnpmApp, 'node_modules/ember-source'));
  check(
    'pnpm: the package is installed as `ember-source`, in the pnpm store layout',
    readJson(join(viaPnpm, 'package.json')).name === 'ember-source-gxt-native' &&
      viaPnpm.includes('/node_modules/.pnpm/') &&
      !existsSync(join(pnpmApp, 'node_modules/@lifeart')),
    relative(pnpmApp, viaPnpm)
  );
  // The guide names no command that serves this build: Vite's preview, as
  // the app's `preview` script runs it.
  await serve('pnpm app: vite preview', 'node_modules/.bin/vite preview', pnpmApp, (url) =>
    checkApp('pnpm production build', url)
  );
  if (runBlock('pnpm-typecheck', PNPM_APP_DIR)) {
    typeErrorsAreReported(
      'pnpm type check: `pnpm typecheck` reports each deliberate type error of a .ts file, of a .gts template and of the Vite config, and nothing else',
      pnpmApp,
      'pnpm',
      ['typecheck'],
      ['.ts', '.gts', '.mjs']
    );
  }
}

finish();
