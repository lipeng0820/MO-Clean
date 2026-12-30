import React from 'react';

/**
 * CJK-Safe Zero-Dependency Markdown Renderer (1:1 parity with macOS MOMarkdownView)
 *
 * Parses headings (#..####), ordered/unordered lists, blockquotes (>), fenced code blocks (```),
 * pipe tables, horizontal dividers (---), links, inline code pills (`code`), and CJK-adjacent
 * **bold** / *italic* (e.g. `**这是什么**：` or `**Antigravity**(及`) while protecting snake_case
 * identifiers (`sqlite3_step`, `Win32_Service`) from accidental italics.
 */

export type MarkdownBlock =
  | { type: 'heading'; level: number; text: string }
  | { type: 'ordered'; marker: string; indent: number; text: string }
  | { type: 'unordered'; indent: number; text: string }
  | { type: 'blockquote'; text: string }
  | { type: 'code'; language: string | null; code: string }
  | { type: 'table'; headers: string[]; rows: string[][] }
  | { type: 'divider' }
  | { type: 'paragraph'; text: string };

export function parseMarkdownBlocks(raw: string): MarkdownBlock[] {
  const lines = raw.replace(/\r\n/g, '\n').replace(/\r/g, '\n').split('\n');
  const blocks: MarkdownBlock[] = [];
  let para: string[] = [];
  let i = 0;

  const flushPara = () => {
    if (para.length === 0) return;
    const text = para.join('\n').trim();
    if (text) blocks.push({ type: 'paragraph', text });
    para = [];
  };

  while (i < lines.length) {
    const line = lines[i];
    const trimmed = line.trim();

    if (!trimmed) {
      flushPara();
      i += 1;
      continue;
    }

    // Fenced code block
    if (trimmed.startsWith('```')) {
      flushPara();
      const lang = trimmed.slice(3).trim() || null;
      const codeLines: string[] = [];
      i += 1;
      while (i < lines.length && !lines[i].trim().startsWith('```')) {
        codeLines.push(lines[i]);
        i += 1;
      }
      if (i < lines.length) i += 1;
      blocks.push({ type: 'code', language: lang, code: codeLines.join('\n') });
      continue;
    }

    // Divider
    if (/^(-{3,}|\*{3,}|_{3,})$/.test(trimmed)) {
      flushPara();
      blocks.push({ type: 'divider' });
      i += 1;
      continue;
    }

    // Heading
    const headingMatch = trimmed.match(/^(#{1,4})\s+(.+)$/);
    if (headingMatch) {
      flushPara();
      blocks.push({ type: 'heading', level: headingMatch[1].length, text: headingMatch[2].trim() });
      i += 1;
      continue;
    }

    // Blockquote
    if (trimmed.startsWith('>')) {
      flushPara();
      const quoteLines: string[] = [];
      while (i < lines.length && lines[i].trim().startsWith('>')) {
        quoteLines.push(lines[i].trim().replace(/^>\s?/, ''));
        i += 1;
      }
      blocks.push({ type: 'blockquote', text: quoteLines.join('\n') });
      continue;
    }

    // Pipe Table
    if (
      trimmed.includes('|') &&
      i + 1 < lines.length &&
      /^\s*\|?[\s:-]+\|[\s|:-]*$/.test(lines[i + 1])
    ) {
      flushPara();
      const splitRow = (r: string) =>
        r
          .trim()
          .replace(/^\|/, '')
          .replace(/\|$/, '')
          .split('|')
          .map((c) => c.trim());
      const headers = splitRow(line);
      i += 2;
      const rows: string[][] = [];
      while (i < lines.length && lines[i].includes('|') && lines[i].trim()) {
        rows.push(splitRow(lines[i]));
        i += 1;
      }
      blocks.push({ type: 'table', headers, rows });
      continue;
    }

    // Ordered list item
    const ordMatch = line.match(/^(\s*)(\d+\.)\s+(.+)$/);
    if (ordMatch) {
      flushPara();
      blocks.push({
        type: 'ordered',
        indent: Math.floor(ordMatch[1].length / 2),
        marker: ordMatch[2],
        text: ordMatch[3],
      });
      i += 1;
      continue;
    }

    // Unordered list item
    const unordMatch = line.match(/^(\s*)[-*+]\s+(.+)$/);
    if (unordMatch) {
      flushPara();
      blocks.push({
        type: 'unordered',
        indent: Math.floor(unordMatch[1].length / 2),
        text: unordMatch[2],
      });
      i += 1;
      continue;
    }

    para.push(line);
    i += 1;
  }

  flushPara();
  return blocks;
}

export function renderInlineMarkdown(text: string): React.ReactNode[] {
  const nodes: React.ReactNode[] = [];
  // Matches `code`, **bold**, [label](url), or *italic* (without eating snake_case underscores)
  const tokenRegex = /(`[^`]+`|\*\*[^*]+?\*\*|\[([^\]]+)\]\((https?:\/\/[^)\s]+)\)|\*[^*\s][^*]*?\*)/g;
  let lastIndex = 0;
  let match: RegExpExecArray | null;
  let key = 0;

  while ((match = tokenRegex.exec(text)) !== null) {
    if (match.index > lastIndex) {
      nodes.push(text.slice(lastIndex, match.index));
    }
    const token = match[0];
    if (token.startsWith('`') && token.endsWith('`')) {
      nodes.push(
        <code key={key++} className="inline-code">
          {token.slice(1, -1)}
        </code>
      );
    } else if (token.startsWith('**') && token.endsWith('**')) {
      nodes.push(<strong key={key++}>{renderInlineMarkdown(token.slice(2, -2))}</strong>);
    } else if (token.startsWith('[') && match[2] && match[3]) {
      nodes.push(
        <a key={key++} href={match[3]} target="_blank" rel="noopener noreferrer">
          {match[2]}
        </a>
      );
    } else if (token.startsWith('*') && token.endsWith('*')) {
      nodes.push(<em key={key++}>{token.slice(1, -1)}</em>);
    } else {
      nodes.push(token);
    }
    lastIndex = match.index + token.length;
  }

  if (lastIndex < text.length) {
    nodes.push(text.slice(lastIndex));
  }
  return nodes;
}

export const MarkdownView: React.FC<{ content: string; className?: string }> = ({ content, className }) => {
  const blocks = parseMarkdownBlocks(content);
  return (
    <div className={`mo-md ${className ?? ''}`}>
      {blocks.map((block, idx) => {
        switch (block.type) {
          case 'heading': {
            const Tag = `h${Math.min(4, Math.max(1, block.level))}` as 'h1' | 'h2' | 'h3' | 'h4';
            return <Tag key={idx}>{renderInlineMarkdown(block.text)}</Tag>;
          }
          case 'ordered':
            return (
              <div key={idx} className="md-list-row" style={{ paddingLeft: `${Math.min(block.indent, 3) * 14}px` }}>
                <span className="md-marker">{block.marker}</span>
                <span>{renderInlineMarkdown(block.text)}</span>
              </div>
            );
          case 'unordered':
            return (
              <div key={idx} className="md-list-row" style={{ paddingLeft: `${Math.min(block.indent, 3) * 14}px` }}>
                <span className="md-marker">•</span>
                <span>{renderInlineMarkdown(block.text)}</span>
              </div>
            );
          case 'blockquote':
            return <blockquote key={idx}>{renderInlineMarkdown(block.text)}</blockquote>;
          case 'code':
            return (
              <pre key={idx}>
                <code>{block.code}</code>
              </pre>
            );
          case 'table':
            return (
              <table key={idx}>
                <thead>
                  <tr>
                    {block.headers.map((h, ci) => (
                      <th key={ci}>{renderInlineMarkdown(h)}</th>
                    ))}
                  </tr>
                </thead>
                <tbody>
                  {block.rows.map((row, ri) => (
                    <tr key={ri}>
                      {block.headers.map((_, ci) => (
                        <td key={ci}>{renderInlineMarkdown(row[ci] ?? '')}</td>
                      ))}
                    </tr>
                  ))}
                </tbody>
              </table>
            );
          case 'divider':
            return <hr key={idx} />;
          case 'paragraph':
            return <p key={idx}>{renderInlineMarkdown(block.text)}</p>;
        }
      })}
    </div>
  );
};
