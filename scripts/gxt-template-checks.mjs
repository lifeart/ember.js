// The syntax checks of the templates ember.js's own builds compile at build
// time (scripts/gxt-native-package/template-checks.mjs, which the gxt-native
// package ships for the builds of apps): the compat and the native test
// pages, the modern-app harness and the rollup builds of Ember's templates.
// The checks are gxt-backend/template-syntax.ts, loaded from its source.

import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
import {
  buildTimeTemplateTools as templateTools,
  checkBuildTimeTemplates,
} from './gxt-native-package/template-checks.mjs';

export { checkBuildTimeTemplates };

const localRequire = createRequire(import.meta.url);
const SYNTAX_SOURCE = fileURLToPath(
  new URL('../packages/@ember/-internals/gxt-backend/template-syntax.ts', import.meta.url)
);
const PROJECT_ROOT = fileURLToPath(new URL('..', import.meta.url));
const GXT_COMPILER_FILE = fileURLToPath(
  new URL('../node_modules/@lifeart/gxt/dist/gxt.compiler.es.js', import.meta.url)
);

/** template-syntax.ts as JavaScript: it imports nothing, so its types are stripped. */
export function templateSyntaxSource() {
  const ts = localRequire('typescript');
  return ts.transpileModule(readFileSync(SYNTAX_SOURCE, 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2022 },
  }).outputText;
}

let templateSyntax = null;

function loadTemplateSyntax() {
  return (templateSyntax ??= import(
    `data:text/javascript;base64,${Buffer.from(templateSyntaxSource(), 'utf8').toString('base64')}`
  ));
}

/**
 * The tools of the checks for a build of this repository: file names in an
 * error are relative to the repository. `gxtCompilerFile` is the file of
 * `@lifeart/gxt/compiler`.
 */
export function buildTimeTemplateTools(gxtCompilerFile = GXT_COMPILER_FILE) {
  return templateTools(gxtCompilerFile, { templateSyntax: loadTemplateSyntax, root: PROJECT_ROOT });
}
