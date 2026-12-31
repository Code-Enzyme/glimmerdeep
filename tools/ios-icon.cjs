// node tools/ios-icon.cjs  -> the iOS app icon, drawn from the game's own Glowmark art like the Android ones
// (tools/make-icons.cjs). One 1024 px square without transparency: iOS rounds the corners and makes the sizes.
const { chromium } = require('playwright');
const path = require('path');
const { pathToFileURL } = require('url');

const SIZE = 1024;
const OUT = 'ios/Glimmerdeep/Resources/Assets.xcassets/AppIcon.appiconset/icon-1024.png';

(async () => {
  const root = path.resolve(__dirname, '..');
  const { build } = await import(pathToFileURL(path.join(root, 'node_modules/esbuild/lib/main.js')).href);
  const res = await build({ entryPoints: [path.join(__dirname, 'icons-entry.js')], bundle: true, format: 'iife', write: false, logLevel: 'error' });
  const js = res.outputFiles[0].text.replace(/<\/script/gi, '<\\/script');
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: SIZE, height: SIZE }, deviceScaleFactor: 1 });
  await page.setContent(`<!doctype html><html><body style="margin:0;background:#2B1E3A"><script>${js}</script></body></html>`);
  await page.waitForFunction(() => window.__icons && window.__icons.ready);
  await page.evaluate(async (n) => {
    const img = new Image();
    img.style.display = 'block';
    img.src = window.__icons.render('store', n, n, 'image/png');
    await img.decode();
    document.body.appendChild(img);
  }, SIZE);
  // a page screenshot has no alpha channel, which the App Store asks of an icon
  await page.screenshot({ path: path.join(root, OUT), type: 'png' });
  await browser.close();
  console.log(`wrote ${OUT}`);
})();
