// Rendert eine Vorschau (tools/preview/view.js) mit Playwright zu PNG.
//   node tools/preview/shot.mjs <daten.json> <ausgabe.png> [query]   z. B. "mode=sheet&w=1600&h=900"
// Mehrere Bilder: node tools/preview/shot.mjs <daten.json> <a.png> <query> <b.png> <query> ...
// Bedient das Repo-Wurzelverzeichnis per HTTP (three.js aus trailer/node_modules) und die Datei unter /data.
// page=ui rendert die Oberfläche (tools/preview/ui.html); bg=<pfad.png> legt ein Bild darunter (/file).
import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { extname, join, resolve } from 'node:path';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const { chromium } = require('playwright');
const ROOT = resolve(new URL('../..', import.meta.url).pathname);
const [dataFile, ...rest] = process.argv.slice(2);
const jobs = [];
for (let i = 0; i < rest.length; i += 2) jobs.push([rest[i], rest[i + 1] || '']);

const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.json': 'application/json', '.woff2': 'font/woff2', '.woff': 'font/woff', '.png': 'image/png' };
const server = createServer(async (req, res) => {
  try {
    const url = new URL(req.url, 'http://x');
    const local = url.pathname === '/data' || url.pathname === '/file';
    const file = url.pathname === '/data' ? resolve(dataFile)
      : url.pathname === '/file' ? resolve(url.searchParams.get('p'))
      : join(ROOT, decodeURIComponent(url.pathname));
    if (!local && !file.startsWith(ROOT)) throw new Error('außerhalb');
    const body = await readFile(file);
    res.writeHead(200, { 'content-type': TYPES[extname(file)] || 'application/octet-stream' });
    res.end(body);
  } catch {
    res.writeHead(404); res.end();
  }
});
await new Promise((r) => server.listen(0, '127.0.0.1', r));
const port = server.address().port;
const browser = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
for (const [out, query] of jobs) {
  const q = new URLSearchParams(query);
  const w = Number(q.get('w') || 1280), h = Number(q.get('h') || 720);
  const page = await browser.newPage({ viewport: { width: w, height: h } });
  page.on('pageerror', (e) => console.error('Seitenfehler:', e.message));
  page.on('console', (m) => { if (m.type() === 'error') console.error('Konsole:', m.text()); });
  const html = q.get('page') === 'ui' ? 'ui.html' : 'index.html';
  await page.goto(`http://127.0.0.1:${port}/tools/preview/${html}?data=/data&${query}`);
  await page.waitForFunction(() => window.__done === true, null, { timeout: 240000 });
  await page.screenshot({ path: out });
  await page.close();
  console.log('→', out);
}
await browser.close();
server.close();
