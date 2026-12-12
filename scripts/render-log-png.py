"""Render a terminal log (.txt/.log) to a PNG 'screenshot' for the report.
Keeps the full text log in evidence/ and produces a labelled image that
Report.md / Report.pdf embed, so every task's evidence is both readable
in GitHub and printable. Usage:
  python scripts/render-log-png.py <in.log> <out.png> <title> [max_lines]
"""
import sys
import textwrap

from PIL import Image, ImageDraw, ImageFont

src, dst, title = sys.argv[1], sys.argv[2], sys.argv[3]
max_lines = int(sys.argv[4]) if len(sys.argv) > 4 else 55

lines = []
with open(src, encoding="utf-8", errors="replace") as f:
    for raw in f.read().splitlines():
        lines.extend(textwrap.wrap(raw, width=118) or [""])
if len(lines) > max_lines:
    lines = lines[:10] + [f"  ... ({len(lines)-max_lines} lines omitted, see {src}) ..."] + lines[-max_lines + 11 :]

try:
    font = ImageFont.truetype("C:/Windows/Fonts/consola.ttf", 19)
    title_font = ImageFont.truetype("C:/Windows/Fonts/consola.ttf", 24)
except Exception:  # noqa: BLE001
    font = ImageFont.load_default()
    title_font = font

line_h, pad = 26, 22
w = 1560
h = pad * 2 + 44 + len(lines) * line_h
img = Image.new("RGB", (w, h), (24, 26, 31))
d = ImageDraw.Draw(img)
d.rectangle([0, 0, w, 58], fill=(38, 44, 63))
d.text((pad, 14), title, fill=(255, 255, 255), font=title_font)
y = 74
for ln in lines:
    color = (255, 110, 110) if "FAILED" in ln else ((130, 230, 150) if ("SUMMARY" in ln or "READY" in ln) else (225, 230, 240))
    d.text((pad, y), ln, fill=color, font=font)
    y += line_h
img.save(dst)
print(f"wrote {dst} ({w}x{h}, {len(lines)} lines)")
