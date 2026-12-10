import { after, before, test } from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { pathToFileURL } from 'node:url';
import { resolve } from 'node:path';
import { chromium } from 'playwright-core';

let browser;
let page;
const sample = await readFile(new URL('../examples/hello.bpmn', import.meta.url), 'utf8');
const externalRequests = [];

before(async () => {
  browser = await chromium.launch({
    executablePath: process.env.CHROME_PATH || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
    headless: true
  });
  page = await browser.newPage();
  page.setDefaultTimeout(5000);
  page.on('request', request => {
    if (/^https?:/.test(request.url())) externalRequests.push(request.url());
  });
  await page.goto(new URL('../Resources/Viewer/index.html', import.meta.url).href);
  await page.waitForFunction(() => !!window.bpmnPreview);
});

after(async () => { await browser?.close(); });

async function load(xml, filename = 'hello.bpmn') {
  await page.evaluate(({ xml, filename }) => window.bpmnPreview.load(xml, filename), { xml, filename });
}

test('renders BPMN with visible upstream attribution and working zoom controls', async () => {
  await load(sample);
  assert.equal(await page.locator('#status').isVisible(), false);
  assert.equal(await page.locator('[data-element-id="View"] .djs-visual').count(), 1);
  const watermark = page.locator('.bjs-powered-by');
  assert.equal(await watermark.isVisible(), true);
  assert.match(await watermark.getAttribute('href'), /^https?:\/\/bpmn.io/);
  const box = await watermark.boundingBox();
  const canvas = await page.locator('#canvas').boundingBox();
  assert.ok(box.x >= canvas.x && box.y >= canvas.y);
  assert.ok(box.x + box.width <= canvas.x + canvas.width);
  assert.ok(box.y + box.height <= canvas.y + canvas.height);
  const before = await page.locator('.viewport').getAttribute('transform');
  await page.locator('#zoom-in').click();
  assert.notEqual(await page.locator('.viewport').getAttribute('transform'), before);
  await page.locator('#fit').click();
  assert.equal(await page.locator('.viewport').getAttribute('transform'), before);
});

test('malformed XML, missing DI, and entity declarations fail visibly and clear the old diagram', async () => {
  for (const xml of ['not XML', sample.replace(/<bpmndi:BPMNDiagram[\s\S]*<\/bpmndi:BPMNDiagram>/, ''),
    '<!DOCTYPE bpmn [<!ENTITY example "test">]>' + sample]) {
    await load(xml);
    assert.equal(await page.locator('#status.error').isVisible(), true);
    assert.equal(await page.locator('[data-element-id="View"]').count(), 0);
  }
  await load(sample);
  assert.equal(await page.locator('#status').isVisible(), false);
});

test('filenames and diagram labels are rendered as text', async () => {
  const filename = '<img src=x onerror="window.injected=true">.bpmn';
  await load(sample.replace('View BPMN diagram', '&lt;script&gt;alert(1)&lt;/script&gt;'), filename);
  assert.equal(await page.locator('#filename').textContent(), filename);
  assert.equal(await page.locator('#filename img').count(), 0);
  assert.equal(await page.evaluate(() => !!window.injected), false);
});

test('switches between multiple BPMN diagrams', async () => {
  const second = sample.match(/<bpmndi:BPMNDiagram[\s\S]*<\/bpmndi:BPMNDiagram>/)[0]
    .replaceAll('Diagram_Hello', 'Diagram_Second').replaceAll('Plane_Hello', 'Plane_Second')
    .replaceAll('_di"', '_second_di"').replace('x="260"', 'x="300"');
  await load(sample.replace('</bpmn:definitions>', second + '</bpmn:definitions>'));
  assert.equal(await page.locator('#diagram-label').isVisible(), true);
  assert.equal(await page.locator('#diagrams option').count(), 2);
  await page.locator('#diagrams').selectOption('1');
  await page.waitForFunction(() => document.querySelector('[data-element-id="View"]')?.getAttribute('transform')?.includes('300'));
  assert.equal(await page.locator('[data-element-id="View"] .djs-visual').count(), 1);
});

test('concurrent loads finish on the newest file', async () => {
  await page.evaluate(async xml => {
    await Promise.all([
      window.bpmnPreview.load(xml, 'first.bpmn'),
      window.bpmnPreview.load('invalid', 'second.bpmn'),
      window.bpmnPreview.load(xml, 'last.bpmn')
    ]);
  }, sample);
  assert.equal(await page.locator('#filename').textContent(), 'last.bpmn');
  assert.equal(await page.locator('#status').isVisible(), false);
});

test('renders optional local BPMN fixtures without copying them into the repository', async () => {
  const files = (process.env.BPMN_TEST_FILES || '').split(':').filter(Boolean);
  for (const file of files) {
    const xml = await readFile(pathToFileURL(resolve(file)), 'utf8');
    await load(xml, file);
    assert.equal(await page.locator('#status').isVisible(), false, `${file}: ${await page.locator('#status').textContent()}`);
  }
});

test('loading and viewing diagrams makes no network requests', () => {
  assert.deepEqual(externalRequests, []);
});
