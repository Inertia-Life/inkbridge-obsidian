const test = require('node:test');
const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const fs = require('node:fs');
const path = require('node:path');
const os = require('node:os');

function convert(input) {
  const run = spawnSync(process.execPath, [path.join(__dirname, 'clipboard-convert.js')], {
    input: JSON.stringify(input), encoding: 'utf8'
  });
  assert.equal(run.status, 0, run.stderr);
  return run.stdout;
}
const rows = '<tr><th>项目</th><th>解释</th></tr>' +
  '<tr><td><code>to(\'cuda\')</code></td><td>搬到显卡</td></tr>';
function wrapped(fragment) {
  return '<html><body><table><tbody><!--StartFragment-->' + fragment +
    '<!--EndFragment--></tbody></table></body></html>';
}

test('clipboard table selection retains rows and inline code without its table ancestor', () => {
  assert.equal(convert({html: wrapped(rows), text: ''}),
    "| 项目 | 解释 |\n| --- | --- |\n| `to('cuda')` | 搬到显卡 |");
});

test('clipboard cell selection preserves a table-shaped fragment', () => {
  const cells = '<td>变量</td><td>说明</td>';
  assert.equal(convert({html: wrapped(cells), text: ''}), '| 变量 | 说明 |\n| --- | --- |');
});

test('image processing preserves selected table structure', () => {
  const vault = fs.mkdtempSync(path.join(os.tmpdir(), 'inkbridge-table-'));
  const settings = path.join(vault, '.obsidian');
  const attachments = path.join(vault, '墨桥附件');
  fs.mkdirSync(settings);
  try {
    const png = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII=';
    const result = convert({html: wrapped(rows + '<tr><td>图片</td><td><img src="data:image/png;base64,' + png + '"></td></tr>'), text: '', vault});
    assert.match(result, /^\| 项目 \| 解释 \|\n\| --- \| --- \|\n\| `to\('cuda'\)` \| 搬到显卡 \|\n\| 图片 \| !\[\[墨桥附件\/inkbridge-[a-f0-9]+\.png\]\] \|$/);
    const names = fs.readdirSync(attachments);
    assert.equal(names.length, 1);
    fs.unlinkSync(path.join(attachments, names[0]));
    fs.rmdirSync(attachments);
  } finally {
    fs.rmdirSync(settings);
    fs.rmdirSync(vault);
  }
});
