// `npm test`: serves the app with Vite, opens tests/index.html in headless
// Chromium and reports the QUnit run. Exits 1 when a test fails or none ran.
import { chromium } from 'playwright';
import { createServer } from 'vite';

const server = await createServer();
await server.listen();
const url = new URL('tests/index.html', server.resolvedUrls.local[0]).href;
const browser = await chromium.launch();
let run;
try {
  const page = await browser.newPage();
  const pageErrors = [];
  page.on('pageerror', (error) => pageErrors.push(error));
  await page.goto(url);
  const done = await page.waitForFunction(() => window.testRun, null, { timeout: 60_000 });
  run = await done.jsonValue();
  if (pageErrors.length > 0) throw pageErrors[0];
} finally {
  await browser.close();
  await server.close();
}

for (const { name, errors } of run.failures) {
  console.error(`not ok: ${name}\n  ${errors.join('\n  ')}`);
}
const { passed, failed, total } = run.counts;
console.log(`${url}: ${passed} passed, ${failed} failed, ${total} total`);
process.exit(run.status === 'passed' && total > 0 ? 0 : 1);
