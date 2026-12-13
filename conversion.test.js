const assert = require('node:assert/strict');
const { convertText, convertHtml } = require('./conversion.js');
const flatAnalogy = `用搬家来类比
概念
类比
CPU 内存
普通仓库
GPU 显存
高速仓库（离计算核心近，搬数据进去才能高速算）
to('cuda')
把货从普通仓库搬到高速仓库
to('cpu')
把货搬回来（比如要打印、要 numpy 操作时）
device
记录张量所在的位置
注意：同一运算的张量要在同一个设备上。`;
const analogyResult = convertText(flatAnalogy);
assert.ok(analogyResult.startsWith('用搬家来类比\n\n| 概念 | 类比 |\n| --- | --- |\n| CPU 内存 | 普通仓库 |'));
assert.ok(analogyResult.includes("| to('cuda') | 把货从普通仓库搬到高速仓库 |"));
assert.ok(analogyResult.includes('| device | 记录张量所在的位置 |\n\n注意：同一运算的张量要在同一个设备上。'));
assert.equal(convertText(analogyResult), analogyResult);
assert.equal(convertText('概念\n类比\n猫\n动物'), '概念\n类比\n猫\n动物');
assert.equal(convertText('说明\n第一段\n第二段\n第三段\n第四段'), '说明\n第一段\n第二段\n第三段\n第四段');
assert.equal(convertText('```text\n' + flatAnalogy + '\n```'), '```text\n' + flatAnalogy + '\n```');
const hardBreakAnalogy = `用搬家来类比
概念
类比
CPU 内存
普通仓库
GPU 显存
高速仓库
device
记录设备
⚠️ 注意：混合设备无法运算
举例：
\`\`\`python
x = torch.tensor([1])
\`\`\`
公式 \\(x^2\\)`.split('\n').map(line => line + '\\').join('\n');
const fixedHardBreak = convertText(hardBreakAnalogy);
assert.ok(fixedHardBreak.includes('| CPU 内存 | 普通仓库 |\n| GPU 显存 | 高速仓库 |\n| device | 记录设备 |\n\n⚠️ 注意：'));
assert.ok(fixedHardBreak.includes('```python\nx = torch.tensor([1])\n```'));
assert.ok(fixedHardBreak.includes('公式 $x^2$'));
assert.equal(convertText(fixedHardBreak), fixedHardBreak);
const literalLatexBreak = flatAnalogy + '\n公式：\n\\[\na\\\\\n b\n\\]';
const wrappedLatexBreak = literalLatexBreak.split('\n').map(line => line + '\\').join('\n');
assert.ok(convertText(wrappedLatexBreak).includes('a\\\\\n b'));
const yuanbaoCode = `device 是干嘛的
import torch

x = torch.tensor([1, 2, 3])
print(x.device)  # cpu
默认情况下，张量在 CPU 上。
#### 把张量搬到 GPU
x = x.to('cuda')    # 或者 x.cuda()
print(x.device)     # cuda:0
核心规则
x = torch.tensor([1, 2, 3]).cuda()
y = torch.tensor([4, 5, 6])      # 默认在 cpu

x + y   # 报错
y = y.cuda()
x + y   # 正常计算
一句话总结`;
const pythonOutput = convertText(yuanbaoCode);
assert.ok(pythonOutput.includes('```python\nimport torch\n\nx = torch.tensor([1, 2, 3])\nprint(x.device)  # cpu\n```'));
assert.ok(pythonOutput.includes('```python\nx = x.to(\'cuda\')    # 或者 x.cuda()\nprint(x.device)     # cuda:0\n```'));
assert.ok(pythonOutput.includes('x + y   # 报错\ny = y.cuda()\nx + y   # 正常计算\n```'));
assert.ok(pythonOutput.includes('默认情况下，张量在 CPU 上。'));
assert.equal(convertText(pythonOutput), pythonOutput);
const breaksSource = yuanbaoCode.split('\n').map(line => line + '\\').join('\n');
const breaksOutput = convertText(breaksSource);
assert.ok(breaksOutput.includes('```python\nimport torch\n\nx = torch.tensor([1, 2, 3])\nprint(x.device)  # cpu\n```'));
assert.ok(breaksOutput.includes('x + y   # 报错\ny = y.cuda()\nx + y   # 正常计算\n```'));
assert.equal(convertText('取 x = 1\n\nx = 1\n\n得到结果。'), '取 x = 1\n\nx = 1\n\n得到结果。');
assert.equal(convertText('```python\nimport torch\nx = torch.tensor([1])\n```'), '```python\nimport torch\nx = torch.tensor([1])\n```');
const bracketAligned = String.raw`得到：
\[
\begin{aligned}
\ell(\boldsymbol\mu,\boldsymbol\Sigma)
={}&-\frac{ND}{2}\ln(2\pi)
-\frac N2\ln|\boldsymbol\Sigma|\\
&-\frac12\sum_{i=1}^{N}(\mathbf{x}_i-\boldsymbol\mu)^T
\end{aligned}
\]
其中第一项与待估计参数无关。`;
const bracketResult = convertText(bracketAligned);
assert.equal((bracketResult.match(/\$\$/g) || []).length, 2);
assert.ok(bracketResult.includes(String.raw`\begin{aligned}`));
assert.ok(bracketResult.includes(String.raw`\sum_{i=1}`));
assert.equal(convertText(bracketResult), bracketResult);
assert.ok(bracketResult.includes('其中第一项与待估计参数无关。'));
const imageAfterMath = '$$\nx^2\n$$![[图片.png]]\n\n## 后续标题';
assert.equal(convertText(imageAfterMath), '$$\nx^2\n$$\n\n![[图片.png]]\n\n## 后续标题');
assert.equal(convertText('```\n' + imageAfterMath + '\n```'), '```\n' + imageAfterMath + '\n```');
const doubleAligned = String.raw`得到：

$$
$$
\begin{aligned}
\ell(\boldsymbol\mu,\boldsymbol\Sigma)
\={}&-\frac{ND}{2}\ln(2\pi)
-\frac N2\ln|\boldsymbol\Sigma|\\
&-\frac12\sum\_{i=1}^{N}(\mathbf{x}\_i-\boldsymbol\mu)
\end{aligned}
$$
$$

其中第一项与待估计参数无关。`;
const alignedResult = convertText(doubleAligned);
assert.equal((alignedResult.match(/\$\$/g) || []).length, 2);
assert.ok(alignedResult.includes(String.raw`={}&-\frac{ND}{2}`));
assert.ok(alignedResult.includes(String.raw`\sum_{i=1}`));
assert.ok(alignedResult.includes(String.raw`\mathbf{x}_i`));
assert.ok(alignedResult.includes(String.raw`\boldsymbol\Sigma|\\`));
assert.ok(alignedResult.includes('其中第一项与待估计参数无关。'));
assert.equal(convertText(alignedResult), alignedResult);
assert.equal(convertText('```latex\n' + doubleAligned + '\n```'), '```latex\n' + doubleAligned + '\n```');
const hardBreakInput = doubleAligned.split('\n').map(line => line + '\\').join('\n');
const hardBreakResult = convertText(hardBreakInput);
assert.equal((hardBreakResult.match(/\$\$/g) || []).length, 2);
assert.ok(hardBreakResult.includes(String.raw`\sum_{i=1}`));
const outlineExample = String.raw`### 第二步

$$
\ell(\mu,\sigma)
=
-\frac N2\ln(2\pi)
$$

### 第三步：对均值求偏导`;
const outlineResult = convertText(outlineExample);
assert.ok(outlineResult.includes(String.raw`\ell(\mu,\sigma)
= -\frac N2\ln(2\pi)`));
assert.ok(outlineResult.includes('### 第三步：对均值求偏导'));
assert.equal(convertText(outlineResult), outlineResult);
assert.ok(convertText(String.raw`\[a
=
b\]`).includes('a\n= b'));
assert.equal(convertText('```\na\n=\nb\n```'), '```\na\n=\nb\n```');
assert.equal(convertText('圆面积 \\(S=\\pi r^2\\)。'), '圆面积 $S=\\pi r^2$。');
assert.equal(convertText('公式：\n\\[\nx^2 + y^2 = z^2\n\\]'), '公式：\n\n$$\nx^2 + y^2 = z^2\n$$');
assert.equal(convertText('```latex\n\\(x\\)\n```\n\n`\\[x\\]`'), '```latex\n\\(x\\)\n```\n\n`\\[x\\]`');
assert.equal(convertText('$$\n\\begin{aligned}x&=1\\end{aligned}\n$$'), '$$\n\\begin{aligned}x&=1\\end{aligned}\n$$');
assert.equal(convertText('\\begin{align}\na&=b\n\\end{align}'), '$$\n\\begin{align}\na&=b\n\\end{align}\n$$');
assert.equal(convertText('| 变量 | 公式 |\n| --- | --- |\n| x | \\(x^2\\) |'), '| 变量 | 公式 |\n| --- | --- |\n| x | $x^2$ |');
assert.equal(convertText('| 变量 | 公式 |\n| --- | --- |\n| x | $$x^2$$ |\n| y | $y^2$ |'), '| 变量 | 公式 |\n| --- | --- |\n| x | $x^2$ |\n| y | $y^2$ |');
const yuanbaoTable = String.raw`| 符号 | 名字 | 是什么 |
| --- | --- | --- |
| \(R(c|\mathbf{x})\) | **条件风险** | 给定样本 \(\mathbf{x}\)，你猜 \(c\) 时的**平均损失** |
| \(R_{\text{exp}}\) | **期望风险** | 所有可能样本上的条件风险的**加权平均** |`;
const convertedTable = convertText(yuanbaoTable);
assert.match(convertedTable, /\$R\(c\\\|\\mathbf\{x\}\)\$/);
assert.match(convertedTable, /\$R_\{\\text\{exp\}\}\$/);
function cells(row) { return row.replace(/^\||\|$/g, '').split(/(?<!\\)\|/).map(x => x.trim()); }
assert.deepEqual(convertedTable.split('\n').map(row => cells(row).length), [3, 3, 3, 3]);
assert.equal(convertText(convertedTable), convertedTable);
const escapedYuanbao = String.raw`| 符号 | 名字 | 是什么 |
| --- | --- | --- |
| \\(R(c\\\|\mathbf{x})\\) | **条件风险** | 给定样本 \\(\mathbf{x}\\)，你猜 \\(c\\) 时的**平均损失** |
| \\(R\_{\text{exp}}\\) | **期望风险** | 条件风险的**加权平均** |`;
const escapedResult = convertText(escapedYuanbao);
assert.ok(escapedResult.includes(String.raw`$R(c\|\mathbf{x})$`));
assert.ok(escapedResult.includes(String.raw`$R_{\text{exp}}$`));
assert.ok(escapedResult.includes(String.raw`给定样本 $\mathbf{x}$，你猜 $c$`));
assert.deepEqual(escapedResult.split('\n').map(row => (row.match(/(?<!\\)\|/g) || []).length), [4, 4, 4, 4]);
assert.equal(convertText(String.raw`| A | B |
| --- | --- |
| $P(A\|B)$ | 值 |`), String.raw`| A | B |
| --- | --- |
| $P(A\|B)$ | 值 |`);
assert.equal(convertText(String.raw`| A | B |
| --- | --- |
| $P(A\\|B)$ | 值 |`), String.raw`| A | B |
| --- | --- |
| $P(A\|B)$ | 值 |`);
assert.equal(convertText(String.raw`| A | B |
| --- | --- |
| $P(A\\\|B)$ | 值 |`), String.raw`| A | B |
| --- | --- |
| $P(A\|B)$ | 值 |`);
assert.equal(convertText(String.raw`| 公式 | 含义 |
| --- | --- |
| $\\\|x\\\|$ | 范数 |`), String.raw`| 公式 | 含义 |
| --- | --- |
| $\\\|x\\\|$ | 范数 |`);
assert.equal(convertText(String.raw`正文 $P(A|B)$`), String.raw`正文 $P(A|B)$`);
assert.equal(convertText('```\n| A | B |\n| -- | -- |\n| $P(A|B)$ | 值 |\n```'), '```\n| A | B |\n| -- | -- |\n| $P(A|B)$ | 值 |\n```');
const mathExample = '理想目标：\n$$f^* = \\arg\\min_{f \\in \\mathcal{F}} R(f)$$\n找到假设空间 $\\mathcal{F}$ 中期望风险最小的模型。\n实际能做到的：\n$$\\widehat{f} = \\arg\\min_{f \\in \\mathcal{F}} \\widehat{R}_D(f)$$';
const mathExpected = '理想目标：\n\n$$\nf^* = \\arg\\min_{f \\in \\mathcal{F}} R(f)\n$$\n\n找到假设空间 $\\mathcal{F}$ 中期望风险最小的模型。\n实际能做到的：\n\n$$\n\\widehat{f} = \\arg\\min_{f \\in \\mathcal{F}} \\widehat{R}_D(f)\n$$';
assert.equal(convertText(mathExample), mathExpected);
assert.equal(convertText('```js\nconst formula = "$$x$$";\n```'), '```js\nconst formula = "$$x$$";\n```');
assert.equal(convertText('内容\n```\n$$f^*=x$$\n```\n后文\n```python\nprint("$$x$$")\n```'), '内容\n\n$$\nf^*=x\n$$\n\n后文\n```python\nprint("$$x$$")\n```');
assert.equal(convertText('```latex\n$$f^*=x$$\n```'), '```latex\n$$f^*=x$$\n```');
assert.equal(convertHtml('<p>ignored in Node</p>', '\\(x\\)'), '$x$');
const { DOMParser } = require('linkedom');
global.DOMParser = class {
  parseFromString(html) { return new DOMParser().parseFromString('<html><body>' + html + '</body></html>', 'text/html'); }
};
const flatHtml = flatAnalogy.split('\n').map(line => '<p>' + line + '</p>').join('');
assert.ok(convertHtml(flatHtml, '').includes("| to('cuda') | 把货从普通仓库搬到高速仓库 |"));
assert.ok(convertHtml(flatHtml, '').includes('注意：同一运算的张量要在同一个设备上。'));
assert.equal(convertHtml('<table><tbody><!--StartFragment--><tr><th>概念</th><th>类比</th></tr><tr><td>CPU</td><td>仓库</td></tr><!--EndFragment--></tbody></table>', ''), '| 概念 | 类比 |\n| --- | --- |\n| CPU | 仓库 |');
assert.equal(convertHtml('<!--StartFragment--><td>CPU</td><td>仓库</td><!--EndFragment-->', ''), '| CPU | 仓库 |\n| --- | --- |');
const copiedHtml = '<div>' + bracketAligned.replace(/\n/g, '<br>') + '</div>';
const copiedHtmlResult = convertHtml(copiedHtml, '');
assert.equal((copiedHtmlResult.match(/\$\$/g) || []).length, 2);
assert.ok(copiedHtmlResult.includes(String.raw`\begin{aligned}`));
assert.ok(copiedHtmlResult.includes('其中第一项与待估计参数无关。'));
assert.equal(convertHtml('<p>说明</p><pre data-language="python"><code>import torch\nx = torch.tensor([1])</code></pre><p>结束</p>', ''), '说明\n\n```python\nimport torch\nx = torch.tensor([1])\n```\n\n结束');
assert.equal(convertHtml('<p>示例 <code>x.device</code></p><code class="language-python">import torch\nprint(torch.cuda.is_available())</code>', ''), '示例 `x.device`\n\n```python\nimport torch\nprint(torch.cuda.is_available())\n```');
assert.equal(convertHtml('<p>无关前文</p><!--StartFragment--><p>中文 \\(x^2\\)</p><!--EndFragment--><p>无关后文</p>', ''), '中文 $x^2$');
assert.equal(convertHtml('<p aria-hidden="true">隐藏副本</p><p style="display:none">重复内容</p><p>正常中文</p>', ''), '正常中文');
assert.equal(convertHtml('<table><tr><th>变量</th><th>公式</th></tr><tr><td>半径</td><td><span class="katex"><math><semantics><annotation encoding="application/x-tex">\\pi r^2</annotation></semantics></math></span></td></tr></table>', ''), '| 变量 | 公式 |\n| --- | --- |\n| 半径 | $\\pi r^2$ |');
assert.equal(convertHtml(String.raw`<table><tr><th>符号</th><th>名字</th></tr><tr><td><span class="katex"><math><annotation encoding="application/x-tex">R(c|\mathbf{x})</annotation></math></span></td><td>条件风险</td></tr></table>`, ''), String.raw`| 符号 | 名字 |
| --- | --- |
| $R(c\|\mathbf{x})$ | 条件风险 |`);
assert.equal(convertHtml('<p>理想目标：</p><pre><code>$$f^* = \\arg\\min_{f \\in \\mathcal{F}} R(f)$$</code></pre><p>找到假设空间 <span class="katex"><math><semantics><annotation encoding="application/x-tex">\\mathcal{F}</annotation></semantics></math></span> 中期望风险最小的模型。</p><p>实际能做到的：</p><pre><code>$$\\widehat{f} = \\arg\\min_{f \\in \\mathcal{F}} \\widehat{R}_D(f)$$</code></pre>', ''), mathExpected.replace('模型。\n实际', '模型。\n\n实际'));
assert.equal(convertHtml('<pre><code class="language-javascript">$$x$$</code></pre>', ''), '```javascript\n$$x$$\n```');
assert.equal(convertHtml('<pre><code>const x = 1;</code></pre>', ''), '```\nconst x = 1;\n```');
assert.equal(convertHtml('<p>图示：</p><img src="https://example.com/图.png" alt="示例"><p>公式 \\(x^2\\)</p>', ''), '图示：\n\n![示例](<https://example.com/图.png>)\n\n公式 $x^2$');
assert.equal(convertHtml('<img src="https://example.com/chart?q=$x$" alt="图">', ''), '![图](<https://example.com/chart?q=$x$>)');
assert.equal(convertHtml('<img src="data:image/png;base64,AAAA" alt="截图">', ''), '[截图：图片数据未能提取]');
assert.equal(convertHtml('<img src="javascript:alert(1)" alt="不安全">', ''), '[不安全：图片数据未能提取]');
assert.equal(convertHtml('<img src="data:image/png;base64,AAAA" alt="截图">', '', {imageHandler: () => '![[图片.png]]'}), '![[图片.png]]');
console.log('Conversion tests passed');
