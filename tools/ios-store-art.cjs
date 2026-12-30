// node tools/ios-store-art.cjs <folder>  -> the App Store's screenshots under ios/AppStore/en-US/screenshots, each under a
// caption (tools/ios-store-captions.mjs). <folder> holds the photos that ios/GlimmerdeepUITests/StoreShots.swift took: the
// "screenshots" artifacts of an iOS run, or the JPEGs in its log (docs/IOS.md). iPhone 6.9-inch and iPad 13-inch; the App Store makes the others from these.
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');
const { pathToFileURL } = require('url');

const OUT = path.resolve(__dirname, '../ios/AppStore/en-US/screenshots');
const DEVICES = { iphone: { width: 1320, height: 2868, corner: 120 }, ipad: { width: 2064, height: 2752, corner: 60 } };

(async () => {
  const from = process.argv[2];
  if (!from) throw new Error('say which folder holds the photos');
  const { CAPTIONS, CAPTION_SHARE, inFullExpedition, PAID_NOTE } = await import(pathToFileURL(path.join(__dirname, 'ios-store-captions.mjs')).href);
  const browser = await chromium.launch();
  let n = 0;
  for (const [device, { width, height, corner }] of Object.entries(DEVICES)) {
    const page = await browser.newPage({ viewport: { width, height }, deviceScaleFactor: 1 });
    fs.mkdirSync(path.join(OUT, device), { recursive: true });
    for (const [name, caption] of Object.entries(CAPTIONS)) {
      const file = ['png', 'jpg'].map((type) => path.join(from, `${device}-store-${name}.${type}`)).find((f) => fs.existsSync(f));
      if (!file) throw new Error(`no photo of ${name} on ${device} in ${from}`);
      const src = `data:image/${file.endsWith('png') ? 'png' : 'jpeg'};base64,${fs.readFileSync(file).toString('base64')}`;
      const lines = caption.split(/(?<=[.,]) /).map((part) => `<span>${part}</span>`).join(' ');   // each part keeps to one line if it can
      const size = Math.round(Math.min(width * 0.068, height * 0.04));
      const band = Math.round(height * CAPTION_SHARE);
      await page.setContent(`<!doctype html><style>
        body { margin: 0; width: ${width}px; height: ${height}px; overflow: hidden; display: flex; flex-direction: column; align-items: center;
          background: radial-gradient(circle ${height * 0.8}px at 50% 0, #4A3563, #2B1E3A 50%, #120C1C); }
        h1 { flex: none; height: ${band}px; margin: 0; padding: 0 60px; box-sizing: border-box; display: grid; place-content: center; justify-items: center; text-align: center;
          text-wrap: balance; color: #F4EAD5; font: 700 ${size}px/1.16 Georgia, 'DejaVu Serif', serif; }
        span { display: inline-block; }
        small { margin-top: 14px; font: 400 ${Math.round(size * 0.48)}px/1.6 Georgia, 'DejaVu Serif', serif; color: #E4D5B6; }
        img { height: ${height - band - 40}px; border-radius: ${corner}px; border: 6px solid #6A5683; box-sizing: border-box; }
      </style><h1><div>${lines}</div>${inFullExpedition.has(name) ? `<small>${PAID_NOTE}</small>` : ''}</h1><img src="${src}">`);
      await page.waitForFunction(() => document.images[0].complete && document.images[0].naturalWidth > 0);
      await page.screenshot({ path: path.join(OUT, device, `${name}.jpg`), type: 'jpeg', quality: 90 });
      n++;
    }
    await page.close();
  }
  await browser.close();
  console.log(`wrote ${n} screenshots`);
})();
