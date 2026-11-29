// Run: node training/tests/static-contract.test.cjs
// Static deployment contract: no external assets, all offline shell resources exist.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const root = path.resolve(__dirname, '..');
const read = name => fs.readFileSync(path.join(root, name), 'utf8');
const files = ['index.html', 'iq.html', 'sw.js', 'manifest.webmanifest', 'icon.svg', 'render-training.yaml'];
for (const file of files) assert.ok(fs.statSync(path.join(root, file)).size > 0, file);
const sw = read('sw.js');
const match = sw.match(/const FILES=\[([^\]]+)\]/);
assert.ok(match, 'service worker must declare precache');
const cached = [...match[1].matchAll(/'\.\/([^']*)'/g)].map(m => m[1] || 'index.html');
for (const file of ['index.html', 'iq.html', 'manifest.webmanifest', 'icon.svg'])
  assert.ok(cached.includes(file), 'missing offline asset: ' + file);
for (const html of ['index.html', 'iq.html']) {
  const page = read(html);
  assert.match(page, /<meta name="viewport"/);
  assert.match(page, /manifest\.webmanifest/);
  assert.match(page, /apple-mobile-web-app-capable/);
  assert.match(page, /updateViaCache:'none'/);
  assert.doesNotMatch(page, /<script[^>]+src=["']https?:/i, 'remote scripts forbidden');
  assert.doesNotMatch(page, /<link[^>]+href=["']https?:/i, 'remote CSS forbidden');
}
const manifest = JSON.parse(read('manifest.webmanifest'));
assert.equal(manifest.scope, './');
assert.equal(manifest.start_url, './');
assert.equal(manifest.id, './');
assert.equal(manifest.display, 'standalone');
assert.ok(manifest.icons.every(i => fs.existsSync(path.join(root, i.src))));
assert.ok(manifest.description && manifest.description.length > 0, 'manifest description');
assert.ok(Array.isArray(manifest.shortcuts) && manifest.shortcuts.some(s => s.url === './iq.html'), 'manifest shortcuts must link IQ');
assert.match(read('iq.html'), /const categories=/);
const render = read('render-training.yaml');
assert.match(render, /runtime:\s*static/);
assert.match(render, /branch:\s*training-v1/);
assert.match(render, /rootDir:\s*training/);
assert.match(render, /staticPublishPath:\s*\./);
assert.match(read('index.html'), /function validBackup\(/);
// iPhone home-screen icon: a real 180x180 PNG apple-touch-icon linked on every page, listed in the manifest and precached.
const icon = fs.readFileSync(path.join(root, 'apple-touch-icon.png'));
assert.deepEqual([...icon.subarray(0, 8)], [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a], 'apple-touch-icon must be a valid PNG');
assert.equal(icon.readUInt32BE(16), 180, 'apple-touch-icon must be 180px wide');
assert.equal(icon.readUInt32BE(20), 180, 'apple-touch-icon must be 180px tall');
assert.ok(manifest.icons.some(i => i.src === 'apple-touch-icon.png' && i.type === 'image/png'), 'manifest must list the PNG icon');
assert.ok(cached.includes('apple-touch-icon.png'), 'apple-touch-icon must be precached for offline');
for (const file of ['index.html', 'iq.html'])
  assert.match(read(file), /<link rel="apple-touch-icon" href="apple-touch-icon\.png">/, 'apple-touch-icon link missing: ' + file);
// PWA manifest must be served with a JSON MIME so installability checks pass.
assert.match(render, /application\/manifest\+json/);
// iPhone Safari mobile hardening: safe-area insets, tap targets and mis-tap prevention on every page.
for (const file of ['index.html', 'iq.html']) {
  const page = read(file);
  assert.match(page, /viewport-fit=cover/, 'viewport must cover the display cutout: ' + file);
  assert.match(page, /env\(safe-area-inset-top\)/, 'safe-area top inset missing: ' + file);
  assert.match(page, /env\(safe-area-inset-bottom\)/, 'safe-area bottom inset missing: ' + file);
  assert.match(page, /min-height:44px/, 'tap targets must be at least 44px: ' + file);
  assert.match(page, /touch-action:manipulation/, 'mis-tap/double-tap-zoom prevention missing: ' + file);
  assert.match(page, /-webkit-text-size-adjust:100%/, 'text size adjustment guard missing: ' + file);
}
assert.match(read('iq.html'), /apple-mobile-web-app-title" content="SAGI IQ"/, 'IQ home-screen label');
console.log('PASS: static shell, offline assets, PWA manifest, PNG icon, manifest MIME, iPhone safe-area/tap hardening and backup hooks');
