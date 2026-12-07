#!/usr/bin/env python3
"""
Converts MO-Clean's ReleaseNote.md into a self-contained, zero-dependency,
Apple Liquid Glass styled HTML page (ReleaseNote.html) bundled inside the DMG.
"""
import html
import re
import sys
from pathlib import Path


def format_inline(text: str) -> str:
    # Escape HTML first
    s = html.escape(text, quote=False)

    # Inline code (`...`) — protect from further formatting
    code_tokens: list[str] = []

    def _stash_code(match: re.Match) -> str:
        idx = len(code_tokens)
        code_tokens.append(f"<code>{match.group(1)}</code>")
        return f"\x00CODE{idx}\x00"

    s = re.sub(r"`([^`]+)`", _stash_code, s)

    # Markdown links [label](url)
    s = re.sub(
        r"\[([^\]]+)\]\((https?://[^)\s]+)\)",
        r'<a href="\2" target="_blank" rel="noopener noreferrer">\1</a>',
        s,
    )

    # Bold **...**
    s = re.sub(r"\*\*([^*]+)\*\*", r"<strong>\1</strong>", s)

    # Italic *...*
    s = re.sub(r"(?<!\*)\*([^*]+)\*(?!\*)", r"<em>\1</em>", s)

    # Restore inline code tokens
    for idx, token in enumerate(code_tokens):
        s = s.replace(f"\x00CODE{idx}\x00", token)

    return s


def markdown_to_html(md_text: str) -> str:
    # Strip HTML comments (maintenance header & future template)
    cleaned = re.sub(r"<!--.*?-->", "", md_text, flags=re.DOTALL).strip()
    lines = cleaned.splitlines()

    out: list[str] = []
    i = 0
    n = len(lines)
    in_release_card = False

    def close_release_card():
        nonlocal in_release_card
        if in_release_card:
            out.append("</section>")
            in_release_card = False

    while i < n:
        line = lines[i]
        stripped = line.strip()

        if not stripped:
            i += 1
            continue

        # Horizontal rule
        if re.match(r"^-{3,}$", stripped):
            i += 1
            continue

        # Top H1 title — skip (rendered in bespoke hero header)
        if stripped.startswith("# "):
            i += 1
            continue

        # Subtitle blockquote directly under H1 before first version card
        if not in_release_card and stripped.startswith(">"):
            i += 1
            continue

        # Version H2 header -> starts a styled Release Card
        if stripped.startswith("## "):
            close_release_card()
            heading = stripped[3:].strip()
            # Split "v1.0.0 — 2026-12-08（...）" cleanly if present
            m = re.match(r"^(v[0-9]+\.[0-9]+\.[0-9]+)\s*[—–-]\s*(.+)$", heading)
            out.append('<section class="release-card">')
            in_release_card = True
            if m:
                ver, meta = m.group(1), m.group(2)
                out.append(
                    f'<div class="release-head">'
                    f'<span class="ver-pill">{html.escape(ver)}</span>'
                    f'<h2 class="release-title">{format_inline(meta)}</h2>'
                    f"</div>"
                )
            else:
                out.append(f'<h2 class="release-title">{format_inline(heading)}</h2>')
            i += 1
            continue

        # H3 section heading inside release card
        if stripped.startswith("### "):
            out.append(f'<h3 class="sec-heading">{format_inline(stripped[4:].strip())}</h3>')
            i += 1
            continue

        # H4 heading
        if stripped.startswith("#### "):
            out.append(f"<h4>{format_inline(stripped[5:].strip())}</h4>")
            i += 1
            continue

        # Blockquote (group consecutive > lines)
        if stripped.startswith(">"):
            bq_lines = []
            while i < n and lines[i].strip().startswith(">"):
                bq_lines.append(lines[i].strip()[1:].strip())
                i += 1
            joined = "<br/>".join(format_inline(l) for l in bq_lines if l)
            out.append(f'<blockquote class="callout">{joined}</blockquote>')
            continue

        # Fenced code block
        if stripped.startswith("```"):
            i += 1
            code_lines = []
            while i < n and not lines[i].strip().startswith("```"):
                code_lines.append(lines[i])
                i += 1
            i += 1
            code_body = html.escape("\n".join(code_lines))
            out.append(f"<pre><code>{code_body}</code></pre>")
            continue

        # Unordered list (supports 1 level of nested sub-items)
        if re.match(r"^[-*]\s+", stripped):
            out.append('<ul class="feature-list">')
            while i < n:
                raw = lines[i]
                st = raw.strip()
                if not st:
                    i += 1
                    break
                indent = len(raw) - len(raw.lstrip(" "))
                m_item = re.match(r"^[-*]\s+(.+)$", st)
                if not m_item:
                    break
                item_html = format_inline(m_item.group(1))
                # Check if next line is indented sub-list
                i += 1
                sub_items = []
                while i < n:
                    sraw = lines[i]
                    sst = sraw.strip()
                    sindent = len(sraw) - len(sraw.lstrip(" "))
                    sm = re.match(r"^[-*]\s+(.+)$", sst)
                    if sm and sindent > indent:
                        sub_items.append(format_inline(sm.group(1)))
                        i += 1
                    else:
                        break
                if sub_items:
                    sub_html = "".join(f"<li>{si}</li>" for si in sub_items)
                    out.append(f'<li>{item_html}<ul class="sub-list">{sub_html}</ul></li>')
                else:
                    out.append(f"<li>{item_html}</li>")
            out.append("</ul>")
            continue

        # Paragraph
        para_lines = [stripped]
        i += 1
        while i < n and lines[i].strip() and not re.match(r"^(#{1,4}\s|[-*]\s|>|---|```)", lines[i].strip()):
            para_lines.append(lines[i].strip())
            i += 1
        out.append(f"<p>{format_inline(' '.join(para_lines))}</p>")

    close_release_card()
    return "\n".join(out)


def build_document(md_path: Path, version: str, sha256: str) -> str:
    md_text = md_path.read_text(encoding="utf-8")
    body_html = markdown_to_html(md_text)
    sha_block = ""
    if sha256:
        sha_block = f"""
        <div class="checksum-bar">
          <div class="checksum-meta">
            <span class="checksum-label">DMG SHA-256 校验值</span>
            <code id="sha256-val" class="checksum-code">{html.escape(sha256)}</code>
          </div>
          <button class="copy-btn" onclick="copySha()" id="copy-btn">复制校验值</button>
        </div>
        """

    return f"""<!DOCTYPE html>
<html lang="zh-Hans">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>MO-Clean（摸可零）v{html.escape(version)} — 版本更新日志</title>
  <style>
    :root {{
      --bg-top: #eaf5ff;
      --bg-mid: #f5f9ff;
      --bg-bot: #eef7f6;
      --card-bg: rgba(255, 255, 255, 0.78);
      --card-border: rgba(21, 41, 91, 0.10);
      --text-main: #0f1c33;
      --text-sec: #4b5d78;
      --text-muted: #7688a3;
      --accent-teal: #10b99e;
      --accent-blue: #2e6bff;
      --accent-navy: #15295b;
      --code-bg: rgba(21, 41, 91, 0.065);
      --callout-bg: linear-gradient(135deg, rgba(16, 185, 158, 0.10), rgba(46, 107, 255, 0.08));
      --shadow: 0 18px 48px rgba(15, 36, 78, 0.08);
    }}
    @media (prefers-color-scheme: dark) {{
      :root {{
        --bg-top: #091321;
        --bg-mid: #0d1828;
        --bg-bot: #0a1724;
        --card-bg: rgba(20, 32, 50, 0.76);
        --card-border: rgba(255, 255, 255, 0.10);
        --text-main: #edf4ff;
        --text-sec: #a8bbd6;
        --text-muted: #7890b0;
        --accent-teal: #2dd4bf;
        --accent-blue: #60a5fa;
        --accent-navy: #dbeafe;
        --code-bg: rgba(255, 255, 255, 0.09);
        --callout-bg: linear-gradient(135deg, rgba(45, 212, 191, 0.12), rgba(96, 165, 250, 0.12));
        --shadow: 0 22px 54px rgba(0, 0, 0, 0.42);
      }}
    }}
    * {{ box-sizing: border-box; }}
    body {{
      margin: 0;
      min-height: 100vh;
      font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "PingFang SC", "Helvetica Neue", sans-serif;
      color: var(--text-main);
      background:
        radial-gradient(900px 480px at 14% 0%, rgba(16, 185, 158, 0.16), transparent 65%),
        radial-gradient(880px 520px at 88% 8%, rgba(46, 107, 255, 0.18), transparent 65%),
        linear-gradient(180deg, var(--bg-top) 0%, var(--bg-mid) 45%, var(--bg-bot) 100%);
      line-height: 1.72;
      -webkit-font-smoothing: antialiased;
      padding: 40px 20px 64px;
    }}
    .wrap {{
      max-width: 860px;
      margin: 0 auto;
    }}
    .hero {{
      display: flex;
      align-items: center;
      justify-content: space-between;
      gap: 20px;
      flex-wrap: wrap;
      padding: 26px 28px;
      border-radius: 22px;
      background: var(--card-bg);
      border: 1px solid var(--card-border);
      backdrop-filter: blur(22px);
      -webkit-backdrop-filter: blur(22px);
      box-shadow: var(--shadow);
      margin-bottom: 22px;
    }}
    .hero-brand {{
      display: flex;
      align-items: center;
      gap: 16px;
    }}
    .mo-icon {{
      width: 56px;
      height: 56px;
      border-radius: 15px;
      background: linear-gradient(135deg, #16dec4 0%, #1b87ff 100%);
      display: flex;
      align-items: center;
      justify-content: center;
      box-shadow: 0 10px 24px rgba(27, 135, 255, 0.28);
      flex-shrink: 0;
    }}
    .hero-title {{
      margin: 0;
      font-size: 23px;
      font-weight: 700;
      letter-spacing: -0.02em;
    }}
    .hero-sub {{
      margin: 3px 0 0;
      font-size: 13px;
      color: var(--text-sec);
    }}
    .badges {{
      display: flex;
      gap: 8px;
      flex-wrap: wrap;
      align-items: center;
    }}
    .badge {{
      display: inline-flex;
      align-items: center;
      gap: 5px;
      padding: 5px 11px;
      border-radius: 999px;
      font-size: 12px;
      font-weight: 600;
      text-decoration: none;
    }}
    .badge-ver {{
      background: rgba(46, 107, 255, 0.14);
      color: var(--accent-blue);
    }}
    .badge-notary {{
      background: rgba(16, 185, 158, 0.15);
      color: var(--accent-teal);
    }}
    .badge-gh {{
      background: var(--code-bg);
      color: var(--text-main);
      border: 1px solid var(--card-border);
    }}
    .badge-gh:hover {{
      border-color: var(--accent-blue);
      color: var(--accent-blue);
    }}
    .release-card {{
      padding: 28px 30px;
      border-radius: 22px;
      background: var(--card-bg);
      border: 1px solid var(--card-border);
      backdrop-filter: blur(20px);
      -webkit-backdrop-filter: blur(20px);
      box-shadow: var(--shadow);
      margin-bottom: 20px;
    }}
    .release-head {{
      display: flex;
      align-items: center;
      gap: 12px;
      flex-wrap: wrap;
      padding-bottom: 14px;
      border-bottom: 1px solid var(--card-border);
      margin-bottom: 18px;
    }}
    .ver-pill {{
      font-family: "SF Mono", Menlo, monospace;
      font-size: 13px;
      font-weight: 700;
      color: #fff;
      background: linear-gradient(135deg, #10b99e, #2e6bff);
      padding: 4px 12px;
      border-radius: 999px;
      letter-spacing: 0.02em;
    }}
    .release-title {{
      margin: 0;
      font-size: 18px;
      font-weight: 650;
    }}
    .callout {{
      margin: 0 0 20px;
      padding: 14px 18px;
      border-radius: 14px;
      background: var(--callout-bg);
      border-left: 3.5px solid var(--accent-teal);
      font-size: 14px;
      color: var(--text-main);
    }}
    .sec-heading {{
      margin: 24px 0 12px;
      font-size: 15.5px;
      font-weight: 700;
      color: var(--accent-navy);
      display: flex;
      align-items: center;
      gap: 6px;
    }}
    .feature-list {{
      margin: 0 0 12px;
      padding-left: 20px;
    }}
    .feature-list > li {{
      margin-bottom: 9px;
      font-size: 14px;
      color: var(--text-main);
    }}
    .sub-list {{
      margin: 6px 0 4px;
      padding-left: 18px;
      list-style-type: circle;
    }}
    .sub-list li {{
      margin-bottom: 5px;
      font-size: 13.5px;
      color: var(--text-sec);
    }}
    strong {{
      font-weight: 650;
      color: var(--text-main);
    }}
    code {{
      font-family: "SF Mono", Menlo, Consolas, monospace;
      font-size: 12.2px;
      padding: 2px 6px;
      border-radius: 6px;
      background: var(--code-bg);
      color: var(--accent-navy);
      word-break: break-all;
    }}
    a {{
      color: var(--accent-blue);
      text-decoration: none;
    }}
    a:hover {{
      text-decoration: underline;
    }}
    .checksum-bar {{
      display: flex;
      align-items: center;
      justify-content: space-between;
      gap: 14px;
      flex-wrap: wrap;
      padding: 14px 18px;
      border-radius: 16px;
      background: var(--card-bg);
      border: 1px solid var(--card-border);
      box-shadow: var(--shadow);
      margin-bottom: 20px;
    }}
    .checksum-meta {{
      display: flex;
      flex-direction: column;
      gap: 4px;
      min-width: 0;
    }}
    .checksum-label {{
      font-size: 11.5px;
      font-weight: 600;
      color: var(--text-muted);
      letter-spacing: 0.03em;
    }}
    .checksum-code {{
      font-size: 12px;
      padding: 3px 8px;
    }}
    .copy-btn {{
      border: 1px solid var(--card-border);
      background: rgba(46, 107, 255, 0.12);
      color: var(--accent-blue);
      font-weight: 600;
      font-size: 12.5px;
      padding: 7px 14px;
      border-radius: 10px;
      cursor: pointer;
      transition: all 0.16s ease;
    }}
    .copy-btn:hover {{
      background: var(--accent-blue);
      color: #fff;
    }}
    footer {{
      text-align: center;
      font-size: 12.5px;
      color: var(--text-muted);
      padding-top: 8px;
    }}
  </style>
</head>
<body>
  <main class="wrap">
    <header class="hero">
      <div class="hero-brand">
        <div class="mo-icon" aria-hidden="true">
          <svg width="36" height="22" viewBox="0 0 36 22" fill="none">
            <rect x="1" y="2" width="34" height="18" rx="9" fill="#0E1C30"/>
            <rect x="8.5" y="7.5" width="7" height="7" rx="3.5" fill="#5EF6EC"/>
            <rect x="20.5" y="7.5" width="7" height="7" rx="3.5" fill="#5EF6EC"/>
          </svg>
        </div>
        <div>
          <h1 class="hero-title">MO-Clean（摸可零）版本更新日志</h1>
          <p class="hero-sub">摸清根因 · 可逆清理 · 零焦虑 — 原生 macOS 宁静取证体检与安全清理管家</p>
        </div>
      </div>
      <div class="badges">
        <span class="badge badge-ver">v{html.escape(version)}</span>
        <span class="badge badge-notary">✓ Apple 官方公证</span>
        <a class="badge badge-gh" href="https://github.com/lipeng0820/MO-Clean" target="_blank" rel="noopener noreferrer">GitHub 仓库 ↗</a>
      </div>
    </header>

    {body_html}

    {sha_block}

    <footer>
      MO-Clean（摸可零）v{html.escape(version)} · Powered by <a href="https://ezmodel.cloud" target="_blank" rel="noopener noreferrer"><strong>EZmodel</strong></a> · 反馈联系：<a href="https://x.com/lipeng0820" target="_blank" rel="noopener noreferrer">@lipeng0820</a> / <a href="mailto:lipeng0820@gmail.com?subject=%E3%80%90MO%E9%97%AE%E9%A2%98%E5%8F%8D%E9%A6%88%E3%80%91">lipeng0820@gmail.com</a>
    </footer>
  </main>
  <script>
    function copySha() {{
      const el = document.getElementById('sha256-val');
      const btn = document.getElementById('copy-btn');
      if (!el || !navigator.clipboard) return;
      navigator.clipboard.writeText(el.textContent.trim()).then(() => {{
        btn.textContent = '✓ 已复制';
        setTimeout(() => btn.textContent = '复制校验值', 1800);
      }});
    }}
  </script>
</body>
</html>
"""


def main():
    if len(sys.argv) < 4:
        print("Usage: render_release_notes_html.py <ReleaseNote.md> <out.html> <version> [sha256]", file=sys.stderr)
        sys.exit(1)
    md_path = Path(sys.argv[1])
    out_path = Path(sys.argv[2])
    version = sys.argv[3]
    sha256 = sys.argv[4] if len(sys.argv) >= 5 else ""
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(build_document(md_path, version, sha256), encoding="utf-8")
    print(f"Rendered {out_path} ({out_path.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
