// Render Resources/Icon/AppIcon.svg into Resources/Icon/AppIcon.icns.
// Run after changing the SVG: npm run icon. The .icns is tracked, so builds don't need Chrome.
import { chromium } from 'playwright-core';
import { execFileSync } from 'node:child_process';
import { mkdtempSync, readFileSync, rmSync, statSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const root = new URL('..', import.meta.url).pathname;
const svg = readFileSync(join(root, 'Resources/Icon/AppIcon.svg'), 'utf8');
const output = join(root, 'Resources/Icon/AppIcon.icns');
const work = mkdtempSync(join(tmpdir(), 'bpmn-icon-'));
const iconset = join(work, 'AppIcon.iconset');
execFileSync('mkdir', ['-p', iconset]);

const browser = await chromium.launch({
  executablePath: process.env.CHROME_PATH || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
});
for (const size of [16, 32, 128, 256, 512]) {
  for (const scale of [1, 2]) {
    const pixels = size * scale;
    // A fresh page per size: resizing one page between screenshots leaves stale tiles.
    const page = await browser.newPage({ viewport: { width: pixels, height: pixels } });
    await page.setContent(`<style>html,body{margin:0;background:transparent;overflow:hidden}svg{display:block;width:${pixels}px;height:${pixels}px}</style>${svg}`);
    const name = scale === 1 ? `icon_${size}x${size}.png` : `icon_${size}x${size}@2x.png`;
    await page.screenshot({ path: join(iconset, name), omitBackground: true });
    await page.close();
  }
}
await browser.close();

execFileSync('iconutil', ['-c', 'icns', iconset, '-o', output]);
rmSync(work, { recursive: true });
if (statSync(output).size < 10000) throw new Error(`${output} looks too small`);
console.log(`Wrote ${output} (${statSync(output).size} bytes).`);
