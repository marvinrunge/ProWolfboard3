// Handy-Test mit echten Multitouch-Ereignissen: node tests/phone.js <ausgabe-praefix>
const { chromium, devices } = require('playwright'); const http = require('http'), fs = require('fs'), path = require('path');
(async () => {
  const out = process.argv[2], root = path.join(__dirname, '../build/web'), T = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm' };
  const srv = http.createServer((q, r) => { const f = path.join(root, q.url.split('?')[0].replace(/\/$/, '/index.html')); fs.existsSync(f) ? (r.setHeader('Content-Type', T[path.extname(f)] || 'application/octet-stream'), fs.createReadStream(f).pipe(r)) : (r.statusCode = 404, r.end()); }).listen(0);
  const b = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  const c = await b.newContext({ ...devices['Pixel 7 landscape'] }), p = await c.newPage(), W = p.viewportSize();
  p.on('console', m => /error/i.test(m.type() + m.text()) && !/ReadPixels|AudioContext/.test(m.text()) && console.log('[konsole]', m.text().slice(0, 300))); p.on('pageerror', e => console.log('[fehler]', e.message));
  const cdp = await c.newCDPSession(p), touch = (type, ...pts) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints: pts.map(([x, y, id]) => ({ x, y, id })) });
  const shot = n => p.screenshot({ path: `${out}_${n}.png` }), w = ms => p.waitForTimeout(ms), k = W.height / 720;
  await p.goto(`http://localhost:${srv.address().port}/index.html`); await w(9000); await shot('menu');
  await p.touchscreen.tap(300 * k, 290 * k); await w(7500);            // Laax antippen
  const V = p.viewportSize(), J = [V.width - 205 * k, V.height - 88 * k, 2], F = [V.width - 327 * k, V.height - 200 * k, 3], S = [190 * k, V.height - 170 * k, 1], R = [S[0] + 85 * k, S[1], 1];
  await touch('touchStart', S); await touch('touchMove', R); await w(500); await touch('touchStart', R, J); await w(600); await shot('lenken');
  await touch('touchEnd', J); await w(250); await touch('touchStart', R, F); await w(350); await shot('luft');       // Sprung losgelassen, Joystick bleibt
  await touch('touchEnd'); await w(300);
  console.log('Vollbild:', await p.evaluate(() => !!document.fullscreenElement)); await p.evaluate(() => document.exitFullscreen().catch(() => {})); await w(500);
  await p.setViewportSize({ width: W.height, height: W.width }); await w(1800); await shot('hoch');
  await p.setViewportSize(W); await w(1800); await shot('pause');
  await b.close(); srv.close();
})();
