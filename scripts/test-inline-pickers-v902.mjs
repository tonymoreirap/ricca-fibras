import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { test } from 'node:test';
import assert from 'node:assert/strict';

function walk(dir) {
  return readdirSync(dir, { withFileTypes: true }).flatMap(e => {
    const path = join(dir, e.name);
    return e.isDirectory() ? walk(path) : /\.(jsx?|tsx?)$/.test(path) ? [path] : [];
  });
}
test('Tons Dellas: seletores devem usar InlinePicker, não select nativo', () => {
  const files = ['app', 'components'].flatMap(walk);
  const offenders = files.filter(path => /<select\b|\bcreateElement\s*\(\s*['"]select['"]/.test(readFileSync(path, 'utf8')));
  assert.deepEqual(offenders, [], 'Substitua seletores nativos por InlinePicker: ' + offenders.join(', '));
});
