// Service worker mínimo: guarda só o "casco" do app (HTML/JS/CSS/imagens do próprio site).
// Nunca guarda chamadas ao Supabase (dados e autenticação sempre vêm da rede).
const CACHE = 'pcp-shell-v1'
self.addEventListener('install', (e) => { self.skipWaiting(); e.waitUntil(caches.open(CACHE).then((c) => c.add('/'))) })
self.addEventListener('activate', (e) => {
  e.waitUntil(caches.keys().then((ks) => Promise.all(ks.filter((k) => k !== CACHE).map((k) => caches.delete(k)))).then(() => self.clients.claim()))
})
self.addEventListener('fetch', (e) => {
  const r = e.request
  const u = new URL(r.url)
  if (r.method !== 'GET' || u.origin !== self.location.origin) return
  if (r.mode === 'navigate') {
    e.respondWith(fetch(r).catch(() => caches.match('/')))
    return
  }
  if (u.pathname.startsWith('/assets/')) {
    e.respondWith(caches.match(r).then((hit) => hit || fetch(r).then((res) => { const c = res.clone(); caches.open(CACHE).then((x) => x.put(r, c)); return res })))
  }
})
