import QUnit from 'qunit';
import 'qunit/qunit/qunit.css';
import './counter-test.gjs';

// The result `npm test` (tests/run.mjs) waits for and prints.
const failures = [];
QUnit.on('testEnd', (test) => {
  if (test.status === 'failed') {
    failures.push({
      name: test.fullName.join(' > '),
      errors: test.errors.map((error) => error.message),
    });
  }
});
QUnit.on('runEnd', (run) => {
  window.testRun = { status: run.status, counts: run.testCounts, failures };
});
