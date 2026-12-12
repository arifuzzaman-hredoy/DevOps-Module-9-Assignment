"""Convert Report.md to Report.pdf with ReportLab Platypus.
Handles headings, paragraphs, lists, blockquotes, code fences, tables
(as wrapped monospace rows), horizontal rules and embedded images.
Usage: python scripts/make-pdf.py [Report.md] [Report.pdf]
"""
import html
import pathlib
import re
import sys

from PIL import Image as PILImage
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle, getSampleStyleSheet
from reportlab.lib.units import mm
from reportlab.platypus import (HRFlowable, Image, PageBreak, Paragraph,
                                Preformatted, SimpleDocTemplate, Spacer)

ROOT = pathlib.Path(__file__).resolve().parent.parent
src = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "Report.md"
dst = pathlib.Path(sys.argv[2]) if len(sys.argv) > 2 else ROOT / "Report.pdf"


def inline(text: str) -> str:
    # Stash code spans first so characters like "*" or "_" inside them
    # (e.g. glob "bazarbd-golden-*") are never seen by italic/bold rules.
    codes: list[str] = []

    def stash(m: re.Match) -> str:
        codes.append(m.group(1))
        return f"\x00{len(codes) - 1}\x00"

    t = re.sub(r"`([^`]+)`", stash, text)
    t = html.escape(t)
    t = re.sub(r"\*\*(.+?)\*\*", r"<b>\1</b>", t)
    t = re.sub(r"(?<!\*)\*(?!\*)(.+?)(?<!\*)\*(?!\*)", r"<i>\1</i>", t)
    t = re.sub(r"\[([^\]]+)\]\(([^)]+)\)", r"\1", t)
    for idx, code in enumerate(codes):
        t = t.replace(f"\x00{idx}\x00", f'<font face="Courier">{html.escape(code)}</font>')
    return t


ss = getSampleStyleSheet()
styles = {
    "h1": ParagraphStyle("h1", parent=ss["Heading1"], fontSize=19, spaceBefore=14, spaceAfter=8),
    "h2": ParagraphStyle("h2", parent=ss["Heading2"], fontSize=15, spaceBefore=12, spaceAfter=6),
    "h3": ParagraphStyle("h3", parent=ss["Heading3"], fontSize=12.5, spaceBefore=10, spaceAfter=4),
    "body": ParagraphStyle("body", parent=ss["BodyText"], fontSize=10.5, leading=15, spaceAfter=6, alignment=4),
    "bullet": ParagraphStyle("bullet", parent=ss["BodyText"], fontSize=10.5, leading=15, leftIndent=14, spaceAfter=3),
    "quote": ParagraphStyle("quote", parent=ss["BodyText"], fontSize=10, leading=14, leftIndent=10, textColor="#444444", spaceAfter=6),
    "code": ParagraphStyle("code", parent=ss["Code"], fontSize=8.5, leading=11, leftIndent=6, spaceAfter=8),
    "cell": ParagraphStyle("cell", parent=ss["Code"], fontSize=8, leading=10.5, spaceAfter=2),
    "caption": ParagraphStyle("caption", parent=ss["BodyText"], fontSize=9, leading=12, alignment=1, textColor="#555555", spaceAfter=8),
}

story = []
lines = src.read_text(encoding="utf-8").splitlines()
i = 0
para: list[str] = []


def flush_para():
    global para
    if para:
        story.append(Paragraph(inline(" ".join(para)), styles["body"]))
        para = []


MAXW = A4[0] - 36 * mm
while i < len(lines):
    line = lines[i]
    stripped = line.strip()
    if stripped.startswith("```"):
        flush_para()
        block = []
        i += 1
        while i < len(lines) and not lines[i].strip().startswith("```"):
            block.append(lines[i])
            i += 1
        story.append(Preformatted(html.escape("\n".join(block)), styles["code"]))
        i += 1
        continue
    if stripped.startswith("!["):
        flush_para()
        m = re.match(r"!\[([^\]]*)\]\(([^)]+)\)", stripped)
        if m:
            alt, rel = m.group(1), m.group(2)
            path = (src.parent / rel) if not pathlib.Path(rel).is_absolute() else pathlib.Path(rel)
            if path.exists():
                w0, h0 = PILImage.open(path).size
                w = min(MAXW, w0)
                story.append(Image(str(path), width=w, height=w * h0 / w0))
                story.append(Paragraph(inline(alt), styles["caption"]))
            else:
                story.append(Paragraph(inline(f"[image missing: {alt} ({rel})]"), styles["body"]))
        i += 1
        continue
    if stripped.startswith("#"):
        flush_para()
        level = len(stripped) - len(stripped.lstrip("#"))
        text = stripped[level:].strip()
        key = "h1" if level <= 1 else ("h2" if level == 2 else "h3")
        story.append(Paragraph(inline(text), styles[key]))
        i += 1
        continue
    if stripped == "---":
        flush_para()
        story.append(HRFlowable(width="100%", thickness=0.7, spaceAfter=8, spaceBefore=4))
        i += 1
        continue
    if stripped.startswith("|"):
        flush_para()
        while i < len(lines) and lines[i].strip().startswith("|"):
            row = lines[i].strip()
            if not re.match(r"^\|[\s:\-|]+\|$", row):  # skip separator row
                cells = [c.strip() for c in row.strip("|").split("|")]
                story.append(Paragraph(inline(" | ".join(cells)), styles["cell"]))
            i += 1
        story.append(Spacer(1, 4))
        continue
    if stripped.startswith(">"):
        flush_para()
        story.append(Paragraph(inline(stripped.lstrip("> ").strip()), styles["quote"]))
        i += 1
        continue
    if re.match(r"^(\-|\d+\.)\s", stripped):
        flush_para()
        story.append(Paragraph(inline(stripped), styles["bullet"], bulletText="•"))
        i += 1
        continue
    if stripped == "":
        flush_para()
        i += 1
        continue
    para.append(stripped)
    i += 1
flush_para()

doc = SimpleDocTemplate(str(dst), pagesize=A4, leftMargin=18 * mm, rightMargin=18 * mm,
                        topMargin=16 * mm, bottomMargin=16 * mm,
                        title="Module 9 - BazarBD Auto Scaling & CI/CD", author="Arifuzzaman Hredoy")
doc.build(story)
print(f"wrote {dst}")
