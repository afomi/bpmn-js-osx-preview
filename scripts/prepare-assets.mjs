import { cp, mkdir, readFile, writeFile } from 'node:fs/promises';

const root = new URL('../', import.meta.url);
const source = new URL('node_modules/bpmn-js/', root);
const target = new URL('Resources/Viewer/vendor/', root);
await mkdir(target, { recursive: true });
await cp(new URL('dist/bpmn-navigated-viewer.production.min.js', source), new URL('bpmn-viewer.js', target));
await cp(new URL('dist/assets/', source), new URL('assets/', target), { recursive: true });
await cp(new URL('LICENSE', source), new URL('LICENSE.bpmn-js', target));
const pkg = JSON.parse(await readFile(new URL('package.json', source), 'utf8'));
await writeFile(new URL('version.json', target), JSON.stringify({ 'bpmn-js': pkg.version }) + '\n');
console.log(`Prepared bpmn-js ${pkg.version} (including its license and unmodified watermark).`);
