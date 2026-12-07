// Guarda o app no celular pra ele abrir mesmo sem internet na feira.
// Sempre tenta a rede primeiro, então uma versão nova aparece assim que houver conexão.
const CACHE = "vendas-v1";
const BASE = ["./", "index.html", "config.js", "manifest.webmanifest", "icon.svg", "icon-192.png", "https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.45.4/dist/umd/supabase.js"];
const DE_FORA = ["cdn.jsdelivr.net", "fonts.googleapis.com", "fonts.gstatic.com"];

async function guardarBase() {
  const c = await caches.open(CACHE);
  for (const url of BASE) {
    try { await c.add(url); } catch (e) { continue; }
  }
}
async function limparAntigos() {
  for (const k of await caches.keys()) if (k !== CACHE) await caches.delete(k);
  await self.clients.claim();
}
async function redeDepoisCache(req) {
  const c = await caches.open(CACHE);
  const daqui = new URL(req.url).origin === self.location.origin;
  try {
    const r = daqui ? await fetch(req.url, { cache: "no-cache", credentials: "same-origin" }) : await fetch(req);
    if (r.ok || r.type === "opaque") await c.put(req, r.clone());
    return r;
  } catch (e) {
    const salvo = await c.match(req, { ignoreSearch: true });
    if (salvo) return salvo;
    throw e;
  }
}
function onInstall(ev) { self.skipWaiting(); ev.waitUntil(guardarBase()); }
function onActivate(ev) { ev.waitUntil(limparAntigos()); }
function onFetch(ev) {
  const req = ev.request;
  if (req.method !== "GET") return;
  const url = new URL(req.url);
  if (url.origin !== self.location.origin && DE_FORA.indexOf(url.hostname) === -1) return;
  ev.respondWith(redeDepoisCache(req));
}

self.addEventListener("install", onInstall);
self.addEventListener("activate", onActivate);
self.addEventListener("fetch", onFetch);
