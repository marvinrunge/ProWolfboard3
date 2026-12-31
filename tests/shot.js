// Bildschirmfotos des Web-Builds: node tests/shot.js <strecke 0=menue> <sekunden,...> <ausgabe-praefix> [touch]
const { chromium } = require('playwright'); const http = require('http'), fs = require('fs'), path = require('path');
(async () => {
  const [, , track, times, out, touch] = process.argv, root = path.join(__dirname, '../build/web');
  const types = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm', '.png': 'image/png' };
  const srv = http.createServer((q, r) => { const f = path.join(root, q.url.split('?')[0].replace(/\/$/, '/index.html')); fs.existsSync(f) ? (r.setHeader('Content-Type', types[path.extname(f)] || 'application/octet-stream'), fs.createReadStream(f).pipe(r)) : (r.statusCode = 404, r.end()); }).listen(0);
  const b = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  const c = await b.newContext({ viewport: { width: 960, height: 540 }, hasTouch: !!touch, isMobile: !!touch }); const p = await c.newPage();
  p.on('console', m => /error|warn/i.test(m.type() + m.text()) && !/ReadPixels|AudioContext/.test(m.text()) && console.log('[konsole]', m.text().slice(0, 300))); p.on('pageerror', e => console.log('[fehler]', e.message));
  await p.goto(`http://localhost:${srv.address().port}/index.html${+track ? '?track=' + track : ''}`);
  if (process.env.PLAY) (async () => { // einfacher Tastenspieler
    await p.waitForTimeout(9000);
    for (;;) { await p.keyboard.down('Space'); await p.waitForTimeout(700); await p.keyboard.up('Space'); await p.keyboard.down(process.env.PLAY); await p.waitForTimeout(150); await p.keyboard.down('KeyX'); await p.waitForTimeout(600); await p.keyboard.up('KeyX'); await p.keyboard.up(process.env.PLAY); await p.waitForTimeout(500); }
  })().catch(() => {});
  let t0 = Date.now();
  for (const t of times.split(',').map(Number)) { await p.waitForTimeout(Math.max(0, t * 1000 - (Date.now() - t0))); await p.screenshot({ path: `${out}_${t}.png`, timeout: 20000 }); }
  await b.close(); srv.close();
})();
