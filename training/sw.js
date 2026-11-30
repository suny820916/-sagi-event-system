const CACHE='sagi-training-11-r7';
const FILES=['./','./index.html','./iq.html','./manifest.webmanifest','./icon.svg','./apple-touch-icon.png'];
const url=f=>new URL(f,self.registration.scope).href;
const NAV=new Set([url('./'),url('./index.html'),url('./iq.html')]);
const offline=()=>new Response('离线缓存尚不可用，请联网后重试',{status:503,headers:{'Content-Type':'text/plain;charset=utf-8'}});
self.addEventListener('install',e=>e.waitUntil((async()=>{const c=await caches.open(CACHE);await c.addAll(FILES.map(f=>new Request(url(f),{cache:'reload'})));if(self.skipWaiting)await self.skipWaiting()})()));
self.addEventListener('activate',e=>e.waitUntil(caches.keys().then(keys=>Promise.all(keys.filter(k=>k.startsWith('sagi-training-')&&k!==CACHE).map(k=>caches.delete(k)))).then(()=>self.clients.claim())));
self.addEventListener('fetch',e=>{
  const canonical=new URL(e.request.url);canonical.search='';
  const navigation=NAV.has(canonical.href)&&e.request.mode==='navigate';
  if(e.request.method!=='GET'||(!navigation&&!FILES.some(f=>url(f)===e.request.url)))return;
  e.respondWith((async()=>{
    let c=null;
    try{c=await caches.open(CACHE)}catch{/* CacheStorage may be unavailable; continue with network. */}
    if(navigation||NAV.has(e.request.url)){
      try{
        const response=await fetch(e.request);
        if(response.ok&&c){try{await c.put(canonical.href,response.clone())}catch{/* Storage quota/private mode: still serve network. */}}
        if(response.status<500)return response;
        if(c){try{const cached=await c.match(canonical.href);if(cached)return cached}catch{}}
        return response
      }catch{
        if(c){try{const cached=await c.match(canonical.href);if(cached)return cached}catch{}}
        return offline()
      }
    }
    if(c){try{const cached=await c.match(e.request);if(cached)return cached}catch{}}
    try{
      const response=await fetch(e.request);
      if(response.ok&&c){try{await c.put(e.request,response.clone())}catch{}}
      return response
    }catch{return offline()}
  })())
});
