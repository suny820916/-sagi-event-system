// Run: node training/tests/sw-runtime.test.cjs
// Exercise service worker behavior in a mocked CacheStorage environment.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const path = require('node:path');
const code = fs.readFileSync(path.join(__dirname, '..', 'sw.js'), 'utf8');
const listeners = {};
const stores = new Map();
const origin = 'https://training.example.test/';
const makeResponse = (body, status = 200) => ({body, status, ok: status >= 200 && status < 300, clone() {return makeResponse(body, status);}});
const caches = {
  async open(name) {
    if (cacheOpenFails) throw Error('cache unavailable');
    if (!stores.has(name)) stores.set(name, new Map());
    const entries = stores.get(name);
    return {
      async addAll(requests) { if (installFails) throw Error('precache failed'); for (const req of requests) entries.set(req.url, makeResponse('cached:' + req.url)); },
      async match(req) { return entries.get(typeof req === 'string' ? req : req.url); },
      async put(req, response) { if (cacheWriteFails) throw Error('quota exceeded'); entries.set(typeof req === 'string' ? req : req.url, response); }
    };
  },
  async keys() { return [...stores.keys()]; },
  async delete(name) { return stores.delete(name); }
};
let installFails = false;
let networkStatus = 200;
let fetches = 0;
let networkDown = false;
let cacheWriteFails = false;
let cacheOpenFails = false;
let skipped = false;
const context = {
  self: {
    registration: {scope: origin},
    clients: {claim: async () => {}},
    skipWaiting: async () => {skipped=true;},
    addEventListener: (name, cb) => {listeners[name] = cb;}
  },
  caches, URL,
  Request: class { constructor(url) {this.url = url;} },
  Response: class { constructor(body, opts) {this.body=body; this.status=opts.status;} },
  fetch: async () => {fetches++; if(networkDown)throw Error('offline'); return makeResponse('network', networkStatus);}
};
vm.runInNewContext(code, context, {filename: 'sw.js'});
const runEvent = async (name, props={}) => {
  let pending;
  listeners[name]({...props, waitUntil: p => {pending=p;}, respondWith: p => {pending=p;}});
  return pending && await pending;
};
(async () => {
  assert.ok(listeners.install && listeners.activate && listeners.fetch);
  stores.set('sagi-training-previous', new Map());
  installFails = true;
  await assert.rejects(runEvent('install'), /precache failed/);
  assert.equal(skipped, false);
  assert.ok(stores.has('sagi-training-previous'));
  stores.delete('sagi-training-previous');
  installFails = false;
  await runEvent('install');
  assert.equal(skipped, true, 'new worker must activate immediately');
  assert.equal(stores.size, 1);
  const cacheName = [...stores.keys()][0];
  for (const f of ['', 'index.html', 'iq.html', 'manifest.webmanifest', 'icon.svg'])
    assert.ok(stores.get(cacheName).has(origin+f), 'not precached: '+f);
  stores.set('sagi-training-obsolete', new Map());
  stores.set('unrelated-cache', new Map());
  await runEvent('activate');
  assert.ok(!stores.has('sagi-training-obsolete'));
  assert.ok(stores.has('unrelated-cache'));

  // HTML/navigation shell is network-first so iOS home-screen launches do not stay pinned to stale app HTML.
  const onlinePage = await runEvent('fetch', {request: {method:'GET',url:origin+'iq.html'}});
  assert.equal(onlinePage.body, 'network');
  assert.equal(fetches, 1);
  assert.equal(stores.get(cacheName).get(origin+'iq.html').body, 'network');

  // When offline, the same navigation falls back to the last cached shell.
  networkDown = true;
  const offlineCached = await runEvent('fetch', {request: {method:'GET',url:origin+'iq.html'}});
  assert.equal(offlineCached.body, 'network');
  networkDown = false;

  await runEvent('fetch', {request: {method:'POST',url:origin+'iq.html'}});
  await runEvent('fetch', {request: {method:'GET',url:origin+'not-cached.json'}});
  assert.equal(fetches, 2, 'unhandled requests must pass through');

  // Static assets remain cache-first.
  const iconCached = await runEvent('fetch', {request: {method:'GET',url:origin+'icon.svg'}});
  assert.match(iconCached.body, /^cached:/);
  assert.equal(fetches, 2);

  // CacheStorage may reject in restricted/private contexts: network must still work.
  cacheOpenFails = true;
  const cacheUnavailable = await runEvent('fetch', {request: {method:'GET',url:origin+'iq.html'}});
  assert.equal(cacheUnavailable.body, 'network');
  networkDown = true;
  const unavailableOffline = await runEvent('fetch', {request: {method:'GET',url:origin+'iq.html'}});
  assert.equal(unavailableOffline.status, 503);
  cacheOpenFails = false;
  networkDown = false;

  // Cache write failure must not discard a successful network response.
  stores.get(cacheName).delete(origin+'iq.html');
  cacheWriteFails = true;
  const quotaFallback = await runEvent('fetch', {request: {method:'GET',url:origin+'iq.html'}});
  assert.equal(quotaFallback.body, 'network');
  cacheWriteFails = false;

  const query = {request:{method:'GET',mode:'navigate',url:origin+'iq.html?day=2'}};
  await runEvent('fetch', query);
  networkDown = true;
  assert.equal((await runEvent('fetch', query)).body, 'network');
  networkDown = false;
  networkStatus = 503;
  assert.equal((await runEvent('fetch', query)).body, 'network');
  networkStatus = 404;
  assert.equal((await runEvent('fetch', query)).status, 404);
  console.log('PASS: SW immediate activation, network-first navigation, offline fallback, cache recovery and exclusions');
})().catch(e=>{console.error(e);process.exitCode=1;});
