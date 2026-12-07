#!/usr/bin/env python3
"""把 docs/sta 下的 markdown 合成 PDF（reportlab，内置中文字体，无需浏览器/LaTeX）。

用法：
    python scripts/ci/md2pdf.py docs/sta
    python scripts/ci/md2pdf.py docs/sta --out docs/sta/sta-tutorial.pdf

依赖：reportlab（已随环境提供）。中文字体用 CID 字体 STSong-Light，不嵌入、不依赖系统字体。
"""
from __future__ import annotations

import html
import re
import sys
from pathlib import Path

from reportlab.lib import colors
from reportlab.lib.enums import TA_LEFT
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle
from reportlab.lib.units import mm
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.cidfonts import UnicodeCIDFont
from reportlab.platypus import (
    HRFlowable, PageBreak, Paragraph, Preformatted, SimpleDocTemplate, Spacer, Table, TableStyle,
)

from reportlab.pdfbase.ttfonts import TTFont

# 正文用雅黑、代码用宋体：两者都覆盖中文 + ASCII + 制表符（ASCII 图不会变方块）
def _reg(name: str, path: str, idx: int = 0) -> bool:
    try:
        pdfmetrics.registerFont(TTFont(name, path, subfontIndex=idx))
        return True
    except Exception:
        return False


WIN = Path(r"C:\Windows\Fonts")
have_yahei = _reg("YaHei", str(WIN / "msyh.ttc"), 0)
have_simsun = _reg("NSimSun", str(WIN / "simsun.ttc"), 1)

if not (have_yahei and have_simsun):
    pdfmetrics.registerFont(UnicodeCIDFont("STSong-Light"))

CN = "YaHei" if have_yahei else "STSong-Light"
MONO = "NSimSun" if have_simsun else CN

PAGE_W, PAGE_H = A4
MARGIN = 16 * mm
USABLE = PAGE_W - 2 * MARGIN

S = {
    "h1": ParagraphStyle("h1", fontName=CN, fontSize=17, leading=24, spaceBefore=0, spaceAfter=10,
                         textColor=colors.HexColor("#111111")),
    "h2": ParagraphStyle("h2", fontName=CN, fontSize=13, leading=19, spaceBefore=14, spaceAfter=6,
                         textColor=colors.HexColor("#1f4e79")),
    "h3": ParagraphStyle("h3", fontName=CN, fontSize=11, leading=16, spaceBefore=10, spaceAfter=4),
    "h4": ParagraphStyle("h4", fontName=CN, fontSize=10.2, leading=15, spaceBefore=8, spaceAfter=3),
    "body": ParagraphStyle("body", fontName=CN, fontSize=9.6, leading=15, spaceBefore=2, spaceAfter=3,
                           alignment=TA_LEFT),
    "quote": ParagraphStyle("quote", fontName=CN, fontSize=9.2, leading=14, leftIndent=8, rightIndent=4,
                            backColor=colors.HexColor("#FFF8E6"), borderPadding=5, spaceBefore=5, spaceAfter=5),
    "bullet": ParagraphStyle("bullet", fontName=CN, fontSize=9.6, leading=14.5, leftIndent=14,
                             bulletIndent=4, spaceBefore=1, spaceAfter=1),
    "cell": ParagraphStyle("cell", fontName=CN, fontSize=8.2, leading=11.5),
    "cellh": ParagraphStyle("cellh", fontName=CN, fontSize=8.4, leading=11.5, textColor=colors.HexColor("#12305a")),
    "code": ParagraphStyle("code", fontName=MONO, fontSize=7.4, leading=9.6),
    "code_cn": ParagraphStyle("code_cn", fontName=CN, fontSize=7.4, leading=10.2),
    "cover": ParagraphStyle("cover", fontName=CN, fontSize=24, leading=34, alignment=1),
    "sub": ParagraphStyle("sub", fontName=CN, fontSize=11, leading=18, alignment=1,
                          textColor=colors.HexColor("#555555")),
    "meta": ParagraphStyle("meta", fontName=CN, fontSize=9, leading=14, alignment=1,
                           textColor=colors.HexColor("#777777")),
}


_BOX = {
    "\u2500": "-", "\u2501": "-", "\u2502": "|", "\u2503": "|",
    "\u250c": "+", "\u2510": "+", "\u2514": "+", "\u2518": "+",
    "\u251c": "+", "\u2524": "+", "\u252c": "+", "\u2534": "+", "\u253c": "+",
    "\u25ba": ">", "\u25c4": "<", "\u25b2": "^", "\u25bc": "v",
    "\u2192": "->", "\u2190": "<-", "\u2212": "-", "\u2013": "-", "\u2014": "-",
    "\u2713": "v", "\u00d7": "x",
}


def norm(text: str) -> str:
    """把字体里可能缺字形的符号换成 ASCII（否则 PDF 里会变成空白/方块）。"""
    for k, v in _BOX.items():
        text = text.replace(k, v)
    return text


def esc(text: str) -> str:
    text = norm(text)
    text = html.escape(text, quote=False)
    text = re.sub(r"`([^`]+)`", r'<font face="Courier" size="8">\1</font>', text)
    text = re.sub(r"\*\*([^*]+)\*\*", r"<b>\1</b>", text)
    text = re.sub(r"\[([^\]]+)\]\(([^)]+)\)", lambda m: m.group(1), text)
    return text


def wrap_code(line: str, width: int = 118) -> list[str]:
    line = norm(line)
    if len(line) <= width:
        return [line]
    out = []
    while len(line) > width:
        out.append(line[:width])
        line = "    " + line[width:]
    out.append(line)
    return out


def parse(md: str) -> list:
    flow = []
    lines = md.splitlines()
    i, n = 0, len(lines)
    while i < n:
        line = lines[i]
        s = line.strip()

        if s.startswith("```"):
            buf = []
            i += 1
            while i < n and not lines[i].strip().startswith("```"):
                buf.extend(wrap_code(lines[i].rstrip()))
                i += 1
            i += 1
            if buf:
                has_cn = any("\u4e00" <= ch <= "\u9fff" for ch in "\n".join(buf))
                flow.append(Preformatted("\n".join(buf), S["code_cn"] if has_cn else S["code"]))
                flow.append(Spacer(1, 3))
            continue

        if s.startswith("|") and i + 1 < n and re.match(r"^\|[\s:\-|]+\|$", lines[i + 1].strip()):
            header = [c.strip() for c in s.strip("|").split("|")]
            rows = []
            i += 2
            while i < n and lines[i].strip().startswith("|"):
                rows.append([c.strip() for c in lines[i].strip().strip("|").split("|")])
                i += 1
            ncols = max(len(header), max((len(r) for r in rows), default=0))
            data = [[Paragraph(esc(c), S["cellh"]) for c in header + [""] * (ncols - len(header))]]
            for r in rows:
                r = r + [""] * (ncols - len(r))
                data.append([Paragraph(esc(c), S["cell"]) for c in r])
            widths = [USABLE / ncols] * ncols
            tbl = Table(data, colWidths=widths, repeatRows=1)
            tbl.setStyle(TableStyle([
                ("GRID", (0, 0), (-1, -1), 0.4, colors.HexColor("#C8CCD2")),
                ("BACKGROUND", (0, 0), (-1, 0), colors.HexColor("#EEF2F7")),
                ("VALIGN", (0, 0), (-1, -1), "TOP"),
                ("LEFTPADDING", (0, 0), (-1, -1), 3),
                ("RIGHTPADDING", (0, 0), (-1, -1), 3),
                ("TOPPADDING", (0, 0), (-1, -1), 2),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 2),
            ]))
            flow.append(tbl)
            flow.append(Spacer(1, 4))
            continue

        m = re.match(r"^(#{1,6})\s+(.*)$", s)
        if m:
            level = len(m.group(1))
            style = S["h1"] if level == 1 else S["h2"] if level == 2 else S["h3"] if level == 3 else S["h4"]
            flow.append(Paragraph(esc(m.group(2)), style))
            i += 1
            continue

        if re.match(r"^-{3,}$", s):
            flow.append(Spacer(1, 4))
            flow.append(HRFlowable(width="100%", thickness=0.5, color=colors.HexColor("#D0D7DE")))
            flow.append(Spacer(1, 4))
            i += 1
            continue

        if s.startswith(">"):
            flow.append(Paragraph(esc(s.lstrip("> ").strip()), S["quote"]))
            i += 1
            continue

        m = re.match(r"^[-*]\s+(.*)$", s)
        if m:
            flow.append(Paragraph(esc(m.group(1)), S["bullet"], bulletText="•"))
            i += 1
            continue

        m = re.match(r"^(\d+)\.\s+(.*)$", s)
        if m:
            flow.append(Paragraph(esc(m.group(2)), S["bullet"], bulletText=f"{m.group(1)}."))
            i += 1
            continue

        if not s:
            i += 1
            continue

        cleaned = re.sub(r"</?(details|summary)[^>]*>", "", s)
        flow.append(Paragraph(f"<b>{esc(cleaned.strip())}</b>" if cleaned != s else esc(s), S["body"]))
        i += 1

    return flow


def on_page(canvas, doc) -> None:
    canvas.saveState()
    canvas.setFont(CN, 8)
    canvas.setFillColor(colors.HexColor("#888888"))
    canvas.drawString(MARGIN, 10 * mm, "FPGA 时序约束与 STA 教程")
    canvas.drawRightString(PAGE_W - MARGIN, 10 * mm, f"第 {doc.page} 页")
    canvas.restoreState()


def build(src: Path, out: Path) -> None:
    files = sorted(p for p in src.glob("*.md") if p.name != "README.md")
    story: list = [Spacer(1, 55 * mm),
                   Paragraph("FPGA 时序约束与 STA 教程", S["cover"]),
                   Spacer(1, 8 * mm),
                   Paragraph("从 slack 公式到造违例、读报告、写约束", S["sub"]),
                   Spacer(1, 30 * mm),
                   Paragraph(f"配套仓库 fpga_learn · 共 {len(files)} 章", S["meta"]),
                   PageBreak()]

    story.append(Paragraph("目录", S["h1"]))
    for idx, f in enumerate(files, 1):
        title = f.read_text(encoding="utf-8").splitlines()[0].lstrip("# ").strip()
        story.append(Paragraph(f"{idx}. {esc(title)}", S["body"]))
    story.append(PageBreak())

    for f in files:
        story.extend(parse(f.read_text(encoding="utf-8")))
        story.append(PageBreak())

    out.parent.mkdir(parents=True, exist_ok=True)
    doc = SimpleDocTemplate(str(out), pagesize=A4,
                            leftMargin=MARGIN, rightMargin=MARGIN,
                            topMargin=14 * mm, bottomMargin=16 * mm,
                            title="FPGA 时序约束与 STA 教程", author="fpga_learn")
    doc.build(story, onFirstPage=on_page, onLaterPages=on_page)
    print(f"已生成 {out} ({out.stat().st_size/1024:.0f} KB, {len(files)} 章)")


if __name__ == "__main__":
    src = Path(sys.argv[1] if len(sys.argv) > 1 else "docs/sta")
    out = Path(sys.argv[3]) if len(sys.argv) > 3 and sys.argv[2] == "--out" else src / "sta-tutorial.pdf"
    build(src, out)
