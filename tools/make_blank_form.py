#!/usr/bin/env python3
"""Rebuilds the in-app blank form from the client's original (which is only read).
Only the staff table body is redrawn. Needs: pypdf, playwright (Chromium)."""
import base64, io
from pathlib import Path
from playwright.sync_api import sync_playwright
from pypdf import PdfReader, PdfWriter

root = Path(__file__).resolve().parent.parent
original = root / 'assets/pdf/Varma_Sharma_Caterers_Event_Form_updated.pdf'
target = root / 'flutter_app/assets/pdf' / original.name
font = base64.b64encode((root / 'assets/fonts/NotoSansTamil-Regular.ttf').read_bytes()).decode()

page = PdfReader(original).pages[0]
W, H = float(page.mediabox.width), float(page.mediabox.height)
LEFT, COL1, COL2, RIGHT, TOP, BOTTOM = 306.45, 404.9, 482.65, 565.8, 104.65, 205.3
rows = ['Number of Packs / நபர்கள்', 'சைவம் (Veg)', 'அசைவம் (Non-Veg)',
        'சர்வீஸ் ஸ்டுடென்ட்ஸ்', 'கிளீனிங்']
h = (BOTTOM - TOP) / len(rows)
svg = [f'<rect x="305.9" y="{TOP-.35}" width="260.6" height="{BOTTOM-TOP+1}" fill="#fff"/>']
def line(x1, y1, x2, y2, c='#9baab8', w=.55):
    svg.append(f'<line x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" stroke="{c}" stroke-width="{w}"/>')
for i, label in enumerate(rows):
    y = TOP + i * h
    if i == 0 or i % 2 == 0:
        svg.append(f'<rect x="{LEFT}" y="{y}" width="{RIGHT-LEFT}" height="{h}" fill="#fafcfb"/>')
    centre = (LEFT + RIGHT) / 2 if i == 0 else (LEFT + COL1) / 2
    svg.append(f'<text x="{centre}" y="{y+h/2+2.4}" text-anchor="middle">{label}</text>')
    if i:
        for a, b in ((COL1, COL2), (COL2, RIGHT)):
            line(a, y, a, y + h)
            if i > 2 or a == COL1:  # pack counts have no contact number
                line(a + 4, y + h - 4, b - 4, y + h - 4, '#d5dade', .5)
    line(LEFT, y + h, RIGHT, y + h)
for x in (LEFT, RIGHT):
    line(x, TOP - .3, x, BOTTOM)
html = f'''<meta charset="utf-8"><style>
@font-face{{font-family:T;src:url(data:font/ttf;base64,{font})}}
@page{{size:{W}pt {H}pt;margin:0}} html,body{{margin:0;background:transparent}}
svg{{display:block}} text{{font:700 6.6px T;fill:#24364b}}</style>
<svg width="{W}pt" height="{H-1}pt" viewBox="0 0 {W} {H-1}">{''.join(svg)}</svg>'''
with sync_playwright() as p:
    browser = p.chromium.launch()
    tab = browser.new_page()
    tab.set_content(html)
    tab.evaluate('document.fonts.ready')
    overlay = tab.pdf(prefer_css_page_size=True)
    browser.close()

writer = PdfWriter(clone_from=original)
writer.pages[0].merge_page(PdfReader(io.BytesIO(overlay)).pages[0])
writer.write(target)
print(target)
