(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory();
  else root.ObsidianConverter = factory();
})(typeof globalThis !== 'undefined' ? globalThis : this, function () {
  'use strict';

  // Leave existing code and math untouched while translating common LaTeX delimiters.
  function convertText(input) {
    let text = String(input || '').replace(/\r\n?/g, '\n').replace(/\u00a0/g, ' ');
    // Some Yuanbao clipboard exports append one Markdown hard-break slash to
    // every line, including table cells and code fences. Remove exactly one
    // only for the known flattened analogy table with a pervasive suffix.
    const initialLines = text.split('\n');
    const meaningful = initialLines.filter(line => line.trim());
    const withoutBreak = line => line.replace(/\\([ \t]*)$/, '$1');
    if (meaningful.length >= 8 && meaningful.filter(line => /\\\s*$/.test(line)).length / meaningful.length >= 0.8 &&
        meaningful.some(line => withoutBreak(line).trim() === '概念') &&
        meaningful.some(line => withoutBreak(line).trim() === '类比')) {
      text = initialLines.map(withoutBreak).join('\n');
    }
    // A line containing only '=' can be mistaken for a Markdown heading
    // underline by Obsidian's outline, even inside display math.
    const safeDisplayMath = math => math.trim()
      .replace(/(?<!\\)\\_(?=[A-Za-z0-9{])/g, '_')
      .replace(/(?<!\\)\\=(?=\{\}&|&)/g, '=')
      .replace(/(^|\n)([ \t]*)=[ \t]*\n[ \t]*/g, '$1$2= ');
    const protectedParts = [];
    const protect = value => { const key = '\u0000' + protectedParts.length + '\u0000'; protectedParts.push(value); return key; };
    text = text.replace(/(^|\n)([ \t]*)(`{3,}|~{3,})([^\n]*)\n([\s\S]*?)\n\2\3[ \t]*(?=\n|$)/g, (match, prefix, indent, fence, language, content) => {
      const value = content.trim();
      if (!language.trim() && (/^\$\$[\s\S]+\$\$$/.test(value) || /^\\\[[\s\S]+\\\]$/.test(value))) return prefix + '\n' + value + '\n';
      return prefix + protect(match.slice(prefix.length));
    });
    // Yuanbao can put each cell of a two-column analogy table on its own
    // line, losing all table markup in the clipboard. Only reconstruct this
    // distinctive header, and require at least two plausible term/value rows.
    // Never infer arbitrary alternating prose as a table.
    {
      const sourceLines = text.split('\n');
      const header = value => value.trim().replace(/^(?:\*\*|__)(.*?)(?:\*\*|__)$/, '$1').trim();
      const next = index => { while (index < sourceLines.length && !sourceLines[index].trim()) index++; return index; };
      const term = value => {
        const s = header(value).replace(/^`(.*)`$/, '$1');
        return s.length > 0 && s.length <= 24 && !/[，。！？：；、|\n]/.test(s) &&
          !/^(?:⚠️?\s*)?(?:注意|提示|总结|小结|例如|解释|说明|备注|拓展|补充)/.test(s) &&
          !/^(?:#{1,6}\s|[-*+]\s|\d+[.)]\s|\$\$|\u0000)/.test(s);
      };
      const cell = value => value.trim().replace(/(\\*)\|/g, (_, slashes) => slashes + (slashes.length % 2 ? '' : '\\') + '|');
      for (let i = 0; i < sourceLines.length; i++) {
        if (header(sourceLines[i]) !== '概念') continue;
        const second = next(i + 1);
        if (second >= sourceLines.length || header(sourceLines[second]) !== '类比') continue;
        let cursor = next(second + 1), end = second;
        const rows = [];
        while (cursor < sourceLines.length && term(sourceLines[cursor])) {
          const valueIndex = next(cursor + 1);
          if (valueIndex >= sourceLines.length || !sourceLines[valueIndex].trim() ||
              /^(?:#{1,6}\s|\u0000|\$\$)/.test(sourceLines[valueIndex].trim())) break;
          rows.push([sourceLines[cursor], sourceLines[valueIndex]]);
          end = valueIndex;
          cursor = next(valueIndex + 1);
        }
        if (rows.length < 2) continue;
        const table = ['| 概念 | 类比 |', '| --- | --- |', ...rows.map(row => '| ' + row.map(cell).join(' | ') + ' |')].join('\n');
        const before = i > 0 && sourceLines[i - 1].trim() ? '\n' : '';
        const after = end + 1 < sourceLines.length && sourceLines[end + 1].trim() ? '\n' : '';
        sourceLines.splice(i, end - i + 1, before + table + after);
      }
      text = sourceLines.join('\n');
    }
    // Some sources copy Python as plain text without code-block markers.
    // Only fence runs with a recognisable Python/PyTorch signal; ambiguous
    // prose and isolated mathematical assignments remain untouched.
    const codeLines = text.split('\n');
    const nonempty = codeLines.filter(line => line.trim() && !line.includes('\u0000'));
    const oddTrailingSlash = line => { const match = line.match(/(\\+)\s*$/); return match && match[1].length % 2 === 1; };
    const markdownBreaks = nonempty.length >= 8 && nonempty.filter(oddTrailingSlash).length / nonempty.length >= 0.8;
    const codeLine = line => markdownBreaks && oddTrailingSlash(line) ? line.replace(/\\(\s*)$/, '$1') : line;
    const strongPython = line => /^(?:\s*)(?:import\s+[A-Za-z_]\w*(?:\s+as\s+\w+)?|from\s+[\w.]+\s+import\s+\w+)(?:\s*#.*)?\s*$/.test(line) || /\b(?:torch\.[A-Za-z_]|print\s*\(|[A-Za-z_]\w*\.(?:cuda|cpu|to|numpy)\s*\()/.test(line);
    const pythonLine = line => {
      const s = line.trim();
      if (!s || s.includes('\u0000') || /^#{1,6}\s/.test(s)) return false;
      if (/^(?:import\s+|from\s+[\w.]+\s+import\s+)/.test(s)) return true;
      if (/^(?:print\s*\(|torch\.[\w.]+\s*\()/.test(s)) return true;
      if (/^[A-Za-z_]\w*(?:\.[A-Za-z_]\w*)?\s*=\s*(?!=).+/.test(s)) return true;
      if (/^[A-Za-z_]\w*(?:\.[A-Za-z_]\w*)?\s*\([^\n]*\)\s*(?:#.*)?$/.test(s)) return true;
      if (/^[A-Za-z_]\w*\s*[+*\/-]\s*[A-Za-z_]\w*\s*#/.test(s)) return true;
      return false;
    };
    for (let i = 0; i < codeLines.length;) {
      if (!pythonLine(codeLine(codeLines[i]))) { i++; continue; }
      let end = i + 1;
      while (end < codeLines.length) {
        if (pythonLine(codeLine(codeLines[end]))) { end++; continue; }
        if (!codeLine(codeLines[end]).trim() && end + 1 < codeLines.length && pythonLine(codeLine(codeLines[end + 1]))) { end += 2; continue; }
        break;
      }
      const block = codeLines.slice(i, end).map(codeLine);
      if (block.some(strongPython)) {
        codeLines.splice(i, end - i, protect('```python\n' + block.join('\n') + '\n```'));
        i++;
      } else i = end;
    }
    text = codeLines.join('\n');
    text = text.replace(/(`+)([^\n]*?)\1/g, match => protect(match));
    text = text.replace(/!\[[^\]\n]*\]\(<[^>\n]*>\)/g, match => protect(match));
    // A pasted image may be attached to the closing delimiter of a block.
    // Separate it only when a display-math block is already open.
    let inDisplayMath = false;
    text = text.split('\n').map(line => {
      if (/^\s*\$\$\s*$/.test(line)) { inDisplayMath = !inDisplayMath; return line; }
      if (inDisplayMath && /^\s*\$\$!\[\[/.test(line)) {
        inDisplayMath = false;
        return line.replace(/^(\s*\$\$)(!\[\[)/, '$1\n\n$2');
      }
      return line;
    }).join('\n');
    // Some copied sources wrap an aligned environment twice and add a
    // Markdown hard-break backslash to every line. Restrict repair to that
    // recognisable shape so separate equations and code are left alone.
    text = text.replace(/^\$\$([\\]?)\n\$\$([\\]?)\n([\s\S]*?^\\end\{aligned\}[^\n]*\n)\$\$([\\]?)\n\$\$([\\]?)(?=\n|$)/gm,
      (match, a, b, body, c, d) => {
        if (!/^\\begin\{aligned\}/.test(body)) return match;
        const hardBreaks = [a, b, c, d].every(Boolean) && body.trimEnd().split('\n').every(line => /\\$/.test(line));
        if ([a, b, c, d].some(Boolean) && !hardBreaks) return match;
        if (hardBreaks) body = body.replace(/\\(?=\n|$)/g, '').replace(/\\{4}(?=\n|$)/g, '\\\\');
        return '$$\n' + body + '$$';
      });
    // A vertical bar within table math must be escaped for Markdown before
    // Obsidian hands the cell to MathJax. Preserve already escaped pipes.
    const lines = text.split('\n');
    const tableLines = new Set();
    function separator(line) {
      let columns = line.trim().replace(/^\|/, '').replace(/\|$/, '').split('|');
      return columns.length >= 2 && columns.every(column => /^\s*:?-{2,}:?\s*$/.test(column));
    }
    for (let i = 1; i < lines.length; i++) {
      if (!separator(lines[i]) || !lines[i - 1].includes('|')) continue;
      tableLines.add(i - 1);
      for (let j = i + 1; j < lines.length && lines[j].trim() && lines[j].includes('|'); j++) tableLines.add(j);
    }
    for (const index of tableLines) {
      // Some sources copy Markdown-escaped LaTeX delimiters as two slashes.
      lines[index] = lines[index].replace(/\\\\\(([^\n]*?)\\\\\)/g, (_, math) => '\\(' + math + '\\)');
      lines[index] = lines[index].replace(/\\\([^\n]*?\\\)|\$\$[^\n]*?\$\$|\$(?!\$)[^\n]*?\$/g,
        math => math.replace(/\\_(?=\{)/g, '_')
          // A bar between two arguments is a conditional bar; sources may
          // repeatedly escape it while copying. Keep paired norm bars intact.
          .replace(/([A-Za-z0-9}])(\\*)\|(?=\\*[A-Za-z0-9{])/g, '$1\\|')
          .replace(/(\\*)\|/g, (_, slashes) => slashes + (slashes.length % 2 ? '' : '\\') + '|'));
    }
    text = lines.join('\n');
    // Obsidian expects display-math delimiters on their own lines.
    text = text.replace(/(?<!\\)\$\$([\s\S]*?)(?<!\\)\$\$/g, (match, math, offset, source) => {
      const start = source.lastIndexOf('\n', offset - 1) + 1;
      const end = source.indexOf('\n', offset + match.length);
      const line = source.slice(start, end < 0 ? source.length : end);
      const before = line.slice(0, offset - start), after = line.slice(offset - start + match.length);
      if (!match.includes('\n') && (before.includes('|') || after.includes('|'))) return protect('$' + math.trim() + '$');
      return '\n\n' + protect('$$\n' + safeDisplayMath(math) + '\n$$') + '\n\n';
    });
    text = text.replace(/(?<!\\)\$(?!\$)(?:\\.|[^$\n])+?(?<!\\)\$/g, match => protect(match));
    // Protect newly created display blocks from the later bare-environment
    // pass, otherwise an aligned environment receives a second $$ wrapper.
    text = text.replace(/\\\[([\s\S]*?)\\\]/g, (_, math) => '\n\n' + protect('$$\n' + safeDisplayMath(math) + '\n$$') + '\n\n');
    text = text.replace(/\\\(([^\n]*?)\\\)/g, (_, math) => '$' + math.trim() + '$');
    text = text.replace(/(^|\n)[ \t]*(\\begin\{(align\*?|aligned|equation\*?|gather\*?|multline\*?)\}[\s\S]*?\\end\{\3\})[ \t]*(?=\n|$)/g,
      (_, prefix, math) => prefix + '$$\n' + math.trim() + '\n$$');
    text = text.replace(/\n{3,}/g, '\n\n').trim();
    return text.replace(/\u0000(\d+)\u0000/g, (_, i) => protectedParts[Number(i)]).trim();
  }

  function convertHtml(html, fallback, options) {
    if (typeof DOMParser === 'undefined') return convertText(fallback || '');
    const source = String(html || '');
    const fragment = source.match(/<!--\s*StartFragment\s*-->([\s\S]*?)<!--\s*EndFragment\s*-->/i);
    let selected = fragment ? fragment[1] : source;
    // Clipboard fragment boundaries can sit inside a table; HTML parsers
    // otherwise discard bare row/cell tags before we can see their structure.
    const trimmed = selected.trim();
    if (/^<tr(?:\s|>)/i.test(trimmed) && /<\/tr\s*>\s*$/i.test(trimmed)) {
      selected = '<table><tbody>' + selected + '</tbody></table>';
    } else if (/^<t[dh](?:\s|>)/i.test(trimmed) && /<\/t[dh]\s*>\s*$/i.test(trimmed)) {
      selected = '<table><tbody><tr>' + selected + '</tr></tbody></table>';
    }
    const doc = new DOMParser().parseFromString(selected, 'text/html');
    const ignored = new Set(['SCRIPT', 'STYLE', 'NOSCRIPT', 'BUTTON', 'SVG']);
    const hidden = node => node.hasAttribute('hidden') || node.getAttribute('aria-hidden') === 'true' || /(?:^|;)\s*(?:display\s*:\s*none|visibility\s*:\s*hidden)\s*(?:!important\s*)?(?:;|$)/i.test(node.getAttribute('style') || '');
    const clean = value => value.replace(/\s+/g, ' ').trim();
    function codeLanguage(node) {
      if (!node) return '';
      const value = node.getAttribute('data-language') || node.getAttribute('data-lang') || '';
      if (/^[\w+-]+$/.test(value)) return value;
      return ((node.getAttribute('class') || '').match(/(?:^|\s)(?:language|lang)-([\w+-]+)/i) || [])[1] || '';
    }
    function fencedCode(content, language) {
      const fence = '`'.repeat(Math.max(3, ...Array.from(content.matchAll(/`+/g), m => m[0].length + 1)));
      return '\n\n' + fence + language + '\n' + content.replace(/\n+$/, '') + '\n' + fence + '\n\n';
    }
    function formula(node) {
      const annotation = node.querySelector('annotation[encoding="application/x-tex"], annotation[encoding="application/x-latex"]');
      const math = node.matches('math') ? node : node.querySelector('math');
      const value = (annotation && annotation.textContent) || (math && (math.getAttribute('alttext') || math.getAttribute('alt'))) || node.getAttribute('data-latex') || node.getAttribute('data-tex');
      if (!value) return null;
      const display = node.matches('.katex-display, .MathJax_Display, [data-display="block"]') || (math && math.getAttribute('display') === 'block');
      return display ? '\n\n$$\n' + value.trim() + '\n$$\n\n' : '$' + value.trim() + '$';
    }
    function cell(node) { return clean(Array.from(node.childNodes).map(n => render(n)).join('')).replace(/(\\*)\|/g, (_, slashes) => slashes + (slashes.length % 2 ? '' : '\\') + '|'); }
    function table(node) {
      const rows = Array.from(node.querySelectorAll('tr')).filter(row => !hidden(row)).map(row => Array.from(row.children).filter(c => /^(TD|TH)$/.test(c.tagName) && !hidden(c)).map(cell)).filter(r => r.length);
      if (!rows.length) return '';
      const width = Math.max(...rows.map(r => r.length));
      const line = row => '| ' + Array.from({length: width}, (_, i) => row[i] || '').join(' | ') + ' |';
      return '\n\n' + line(rows[0]) + '\n' + line(Array(width).fill('---')) + (rows.length > 1 ? '\n' + rows.slice(1).map(line).join('\n') : '') + '\n\n';
    }
    function render(node, depth) {
      depth = depth || 0;
      if (node.nodeType === 3) return node.nodeValue.replace(/\u00a0/g, ' ');
      if (node.nodeType !== 1 || ignored.has(node.tagName) || hidden(node)) return '';
      if (node.matches('.katex-display, .katex, .MathJax, .MathJax_Display, math, [data-latex], [data-tex]')) {
        const result = formula(node);
        if (result !== null) return result;
      }
      const tag = node.tagName;
      if (tag === 'TABLE') return table(node);
      if (tag === 'PRE') {
        const code = node.querySelector('code');
        const language = codeLanguage(code) || codeLanguage(node);
        const content = (code || node).textContent.replace(/\n+$/, '');
        // Some sources wrap an entire display equation in <pre><code> even
        // though it is math, not a code example. Only unwrap fully-delimited
        // display math and never reinterpret an explicitly unrelated language.
        const standaloneMath = content.trim();
        if ((!language || /^(?:math|latex|tex)$/i.test(language)) &&
            (/^\$\$[\s\S]+\$\$$/.test(standaloneMath) || /^\\\[[\s\S]+\\\]$/.test(standaloneMath))) {
          return '\n\n' + standaloneMath + '\n\n';
        }
        return fencedCode(content, language);
      }
      const inside = () => Array.from(node.childNodes).map(n => render(n, depth + 1)).join('');
      if (tag === 'BR') return '\n';
      if (tag === 'HR') return '\n\n---\n\n';
      if (tag === 'IMG') {
        const alt = (node.getAttribute('alt') || '图片').replace(/[\r\n\[\]]/g, ' ').trim() || '图片';
        const src = (node.getAttribute('src') || node.getAttribute('data-src') || '').trim();
        if (options && typeof options.imageHandler === 'function') {
          const replacement = options.imageHandler({ src, alt });
          if (typeof replacement === 'string') return replacement;
        }
        // Markdown can carry stable web addresses across applications; local
        // blob/data/file URLs cannot be assumed available in another app.
        if (/^(https?:)?\/\//i.test(src)) {
          const url = (src.startsWith('//') ? 'https:' + src : src).replace(/[\s<>]/g, c => encodeURIComponent(c));
          return '![' + alt + '](<' + url + '>)';
        }
        return '[' + alt + '：图片数据未能提取]';
      }
      if (tag === 'CODE') {
        const content = node.textContent;
        const language = codeLanguage(node);
        if (content.includes('\n') || language) return fencedCode(content, language);
        const fence = content.includes('`') ? '``' : '`'; return fence + content + fence;
      }
      if (/^H[1-6]$/.test(tag)) return '\n\n' + '#'.repeat(Number(tag[1])) + ' ' + inside().trim() + '\n\n';
      if (tag === 'STRONG' || tag === 'B') return '**' + inside() + '**';
      if (tag === 'EM' || tag === 'I') return '*' + inside() + '*';
      if (tag === 'DEL' || tag === 'S') return '~~' + inside() + '~~';
      if (tag === 'A') { const label = inside(); const href = node.getAttribute('href'); return href && !/^javascript:/i.test(href) ? '[' + label + '](' + href + ')' : label; }
      if (tag === 'LI') { const siblings = node.parentElement && node.parentElement.tagName === 'OL'; const num = siblings ? Array.from(node.parentElement.children).filter(n => n.tagName === 'LI').indexOf(node) + 1 + '. ' : '- '; return num + inside().trim() + '\n'; }
      if (tag === 'BLOCKQUOTE') return '\n\n' + inside().trim().split('\n').map(line => '> ' + line).join('\n') + '\n\n';
      if (['P', 'DIV', 'SECTION', 'ARTICLE', 'UL', 'OL'].includes(tag)) return '\n\n' + inside().trim() + '\n\n';
      return inside();
    }
    const rendered = Array.from(doc.body.childNodes).map(n => render(n)).join('');
    return convertText(rendered || fallback || '');
  }
  return { convertText, convertHtml };
});
