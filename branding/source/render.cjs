// Renders PNG, PDF and icon bitmaps from the SVGs written by build.py.
const fs = require('fs'), path = require('path');
const { chromium } = require('playwright');
const root = path.resolve(__dirname, '../..'), b = path.join(root, 'branding');
const read = f => fs.readFileSync(path.join(root, f), 'utf8');

(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage();
  const box = s => s.match(/viewBox="([^"]+)"/)[1].split(' ').map(Number).slice(2);
  async function png(svg, out, w, h, opaque) {
    await page.setViewportSize({ width: w, height: h });
    // Paint the page in the artwork's own background so rounding never leaves a translucent edge.
    const bg = (svg.match(/<rect [^>]*fill="(#[0-9A-F]{6})"/) || [])[1] || 'transparent';
    await page.setContent(`<style>*{margin:0}rect{shape-rendering:crispEdges}html{background:${bg}}svg{display:block;width:${w}px;height:${h}px}</style>${svg}`);
    fs.mkdirSync(path.dirname(path.join(root, out)), { recursive: true });
    await page.screenshot({ path: path.join(root, out), omitBackground: !opaque });
  }
  for (const f of fs.readdirSync(path.join(b, 'exports/svg'))) {
    const svg = read(`branding/exports/svg/${f}`), [w, h] = box(svg), name = f.replace('.svg', '');
    const width = f.includes('symbol') ? 1024 : 2400;
    await png(svg, `branding/exports/png/${name}.png`, width, Math.round(width * h / w));
    if (/mono-black|on-light|on-dark/.test(f)) {
      await page.setContent(`<style>@page{size:${w}px ${h}px;margin:0}*{margin:0}svg{display:block;width:${w}px;height:${h}px}</style>${svg}`);
      await page.pdf({ path: path.join(b, `exports/pdf/${name}.pdf`), width: `${w}px`, height: `${h}px`, printBackground: true, pageRanges: '1' });
    }
  }
  const icon = read('branding/app-icons/elha-icon.svg'), lime = read('branding/app-icons/elha-icon-lime.svg'), tinted = read('branding/app-icons/elha-icon-tinted.svg');
  const ios = 'native/Forma/Assets.xcassets/AppIcon.appiconset';
  await png(icon, `${ios}/elha-icon.png`, 1024, 1024, true);
  await png(icon, `${ios}/elha-icon-dark.png`, 1024, 1024, true);
  await png(tinted, `${ios}/elha-icon-tinted.png`, 1024, 1024, true);
  await png(icon, 'branding/app-icons/elha-icon-1024.png', 1024, 1024, true);
  await png(lime, 'branding/app-icons/elha-icon-lime-1024.png', 1024, 1024, true);
  await png(icon, 'branding/app-icons/elha-play-store-512.png', 512, 512, true);
  for (const s of [16, 32, 48, 180, 192]) await png(icon, `branding/app-icons/elha-web-${s}.png`, s, s, true);
  const mark = read('branding/exports/svg/elha-symbol-on-dark.svg');
  for (const s of [1, 2, 3]) await png(`<div style="width:${72 * s}px;height:${72 * s}px">${mark}</div>`, `native/Forma/Assets.xcassets/LaunchMark.imageset/launch-mark@${s}x.png`, 72 * s, 72 * s);
  await browser.close();
})();
