"""Makes every Umbra logo file from two sources:
  source/blade.svg            the blade (Follow-through), drawn in the base palette below
  Umbra/Resources/Fonts/Comfortaa-Medium.ttf  the name 'umbra' in lowercase (OFL), as in the app
The final mark is the blade mirrored and 10% taller, with a brighter blue edge.

Run from the repo root:  python3 design/brand.py   (needs: pip install cairosvg pillow fonttools)
"""
import io, json, math, os, re
import cairosvg
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
D = os.path.join(ROOT, "design")
A = os.path.join(ROOT, "Umbra", "Resources", "Assets.xcassets")

# name, background, deepest, mid, light, accent
PALETTES = {
    "Ice":      ("#0B1218", "#04070A", "#5E7A88", "#EAF8FF", "#7FE0FF"),
    "Navy":     ("#07112A", "#020615", "#3B5C99", "#EAF2FF", "#3D8BFF"),
    "Silver":   ("#0E1015", "#05060A", "#6B7686", "#F2F4F7", "#C9D1DB"),
    "Original": ("#0E1015", "#05060A", "#6B7686", "#F2F4F7", "#2E9BFF"),
    # The app's other themes (AppTheme in UmbraKit).
    "Sakura":    ("#160D14", "#0B0509", "#8E5F76", "#FFEAF1", "#FF9EBB"),
    "Matcha":    ("#0B1410", "#040906", "#5F8468", "#F3FAE6", "#B9E08C"),
    "Eclipse":   ("#000000", "#0A0806", "#7D6F55", "#FBF3E0", "#E6D0A0"),
    # On a light page the blade is deep sea blue and its tips stay dark enough to see.
    "Pearl":     ("#56798A", "#0D2430", "#2F5A6C", "#7798A6", "#265466"),
}

# On the Home Screen Pearl's blade lies on the theme's beige page.
ICON_BACKS = {"Pearl": "#E8DDCB"}

def _hx(c): c = c.lstrip("#"); return tuple(int(c[i:i + 2], 16) for i in (0, 2, 4))
def _mix(a, b, t): a, b = _hx(a), _hx(b); return "#%02X%02X%02X" % tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(3))

BOOST = 0.20        # Dec 19: the blade's gradient lifted 20% so it reads better on the Home Screen
ICON_BOOST = 0.45   # Dec 20: the app icon's blade lifted more, so the whole U stands out (not just its edge)

def recolor(svg, name, boost=None):
    boost = BOOST if boost is None else boost
    bg, deep, mid, light, acc = PALETTES[name]
    deep, mid = _mix(deep, mid, boost * 1.5), _mix(mid, light, boost)
    table = {"#0E1015": bg, "#05060A": deep, "#1A1E26": _mix(bg, mid, .18), "#2A303B": _mix(bg, mid, .38),
             "#3A4250": _mix(bg, mid, .55), "#6B7686": mid, "#9AA3B0": _mix(mid, light, .4), "#F2F4F7": light, "#2E9BFF": acc}
    return re.sub(r"#[0-9A-Fa-f]{6}\b", lambda m: table.get(m.group(0).upper(), m.group(0)), svg)

# ---- the mark -------------------------------------------------------------------------
_src = open(os.path.join(D, "source", "blade.svg")).read()
_defs = _src[_src.index("<defs>"):_src.index("</defs>") + 7].replace("w1-", "um-")
_defs = _defs.replace('<stop offset="0" stop-color="#2E9BFF" stop-opacity="0"/><stop offset="0.5" stop-color="#2E9BFF"/><stop offset="1" stop-color="#2E9BFF" stop-opacity="0"/>',
                      '<stop offset="0" stop-color="#2E9BFF" stop-opacity="0.25"/><stop offset="0.35" stop-color="#2E9BFF"/><stop offset="0.8" stop-color="#2E9BFF"/><stop offset="1" stop-color="#2E9BFF" stop-opacity="0.2"/>')

def _bez(p0, p1, p2, p3, n=60):
    return [tuple((1 - t) ** 3 * p0[k] + 3 * (1 - t) ** 2 * t * p1[k] + 3 * (1 - t) * t * t * p2[k] + t ** 3 * p3[k] for k in (0, 1))
            for t in (i / n for i in range(n + 1))]

def _sliver(pts, wmax):
    inner = []
    for i, (x, y) in enumerate(pts):
        a, b = pts[max(i - 1, 0)], pts[min(i + 1, len(pts) - 1)]
        dx, dy = b[0] - a[0], b[1] - a[1]; L = math.hypot(dx, dy) or 1
        w = wmax * math.sin(math.pi * i / (len(pts) - 1)) ** 0.7
        inner.append((x + dy / L * w, y - dx / L * w))
    return "M" + " L".join(f"{x:.2f} {y:.2f}" for x, y in pts + inner[::-1]) + " Z"

OUTER1 = ((50, 24), (42, 108), (64, 174), (104, 174)); OUTER2 = ((104, 174), (142, 174), (160, 130), (164, 82))
INNER1 = ((50, 24), (66, 110), (82, 134), (108, 134)); INNER2 = ((108, 134), (132, 134), (148, 118), (164, 82))
BODY = "M50 24 C42 108, 64 174, 104 174 C142 174, 160 130, 164 82 C148 118, 132 134, 108 134 C82 134, 66 110, 50 24 Z"
FLIP = "matrix(-1 0 0 1.1 200 -8.4)"   # mirrored, 10% taller; still fits 0..200
def flip(x, y): return 200 - x, 1.1 * y - 8.4

def mark_group():
    rim = _sliver(_bez(*OUTER1) + _bez(*OUTER2)[1:], 4.2)
    edge = _sliver(_bez(*OUTER1), 3.8)
    return (f'{_defs}<g transform="{FLIP}"><path d="{BODY}" fill="url(#um-swing)"/>'
            f'<path d="{rim}" fill="url(#um-rim)"/><path d="{edge}" fill="url(#um-edge)"/></g>')

MARK_BOX = (6.5, 13, 175)   # square around the mark: x, y, side (in the 200 box)
# App icon crop (Dec 20): the blade fills 70% of the icon's height (was 82%, briefly 64%), like most logo icons
# (Apple's grid keeps a glyph within roughly 60-66%). Centred left-right on the blade, and set a little
# high because the heavy bowl sits low, so it looks centred rather than measures centred.
ICON_FILL = 0.70
_ICON_SIDE = 164.8 / ICON_FILL   # 164.8 = the blade's height in the 200 box
ICON_BOX = (97.5 - _ICON_SIDE / 2, 107 - _ICON_SIDE / 2, _ICON_SIDE)

def svg(inner, box, bg=None):
    x, y, s = box
    rect = f'<rect x="{x}" y="{y}" width="{s}" height="{s}" fill="{bg}"/>' if bg else ""
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{x} {y} {s} {s}" width="{s}" height="{s}">{rect}{inner}</svg>'

def centerline(n=48):
    """Middle of the blade, from the short tip to the tall tip, in 0...1 of MARK_BOX (for the draw-in animation)."""
    mid = [((a[0] + b[0]) / 2, (a[1] + b[1]) / 2) for a, b in zip(_bez(*OUTER1, n), _bez(*INNER1, n))]
    mid += [((a[0] + b[0]) / 2, (a[1] + b[1]) / 2) for a, b in zip(_bez(*OUTER2, n), _bez(*INNER2, n))][1:]
    x0, y0, s = MARK_BOX
    pts = [((fx - x0) / s, (fy - y0) / s) for fx, fy in (flip(*p) for p in mid)]
    return pts[::-1]

def png(svg_text, px, rgb=False):
    im = Image.open(io.BytesIO(cairosvg.svg2png(bytestring=svg_text.encode(), output_width=px, output_height=px)))
    return im.convert("RGB") if rgb else im

# ---- the wordmark ---------------------------------------------------------------------
# Lowercase "umbra" in Comfortaa Medium, the same font file and spacing the app uses (UmbraName in Splash.swift).
FONT = os.path.join(ROOT, "Umbra", "Resources", "Fonts", "Comfortaa-Medium.ttf")

def wordmark_svg(fill="#EAF8FF", bg=None, w=1200, h=300, text="umbra", tracking=0.025):
    from fontTools.ttLib import TTFont
    from fontTools.pens.svgPathPen import SVGPathPen
    font = TTFont(FONT)
    glyphs, cmap, upm = font.getGlyphSet(), font.getBestCmap(), font["head"].unitsPerEm
    hmtx = font["hmtx"]
    names = [cmap[ord(c)] for c in text]
    advances = [hmtx[n][0] + tracking * upm for n in names]
    total = sum(advances) - tracking * upm
    scale = (w * 0.62) / total
    ascender = getattr(font["OS/2"], "sCapHeight", 0) or upm * 0.7   # the stem of b reaches about cap height
    base = h / 2 + ascender * scale / 2
    x = (w - total * scale) / 2
    paths = []
    for name, adv in zip(names, advances):
        pen = SVGPathPen(glyphs)
        glyphs[name].draw(pen)
        paths.append(f'<path transform="translate({x:.2f},{base:.2f}) scale({scale:.5f},{-scale:.5f})" d="{pen.getCommands()}"/>')
        x += adv * scale
    back = f'<rect width="{w}" height="{h}" fill="{bg}"/>' if bg else ""
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">{back}'
            f'<g fill="{fill}">{"".join(paths)}</g></svg>')

def wordmark_png(px_w, px_h):
    s = wordmark_svg()
    return Image.open(io.BytesIO(cairosvg.svg2png(bytestring=s.encode(), output_width=px_w, output_height=px_h)))

# ---- write everything ------------------------------------------------------------------
def _imageset(name, sizes, render):
    d = os.path.join(A, f"{name}.imageset"); os.makedirs(d, exist_ok=True)
    for f in os.listdir(d): os.remove(os.path.join(d, f))
    images = []
    for scale, size in sizes:
        fn = f"{name}{'' if scale == 1 else f'@{scale}x'}.png"
        render(size).save(os.path.join(d, fn)); images.append({"filename": fn, "idiom": "universal", "scale": f"{scale}x"})
    json.dump({"images": images, "info": {"author": "xcode", "version": 1}}, open(os.path.join(d, "Contents.json"), "w"), indent=2)

def _iconset(name, image):
    d = os.path.join(A, f"{name}.appiconset"); os.makedirs(d, exist_ok=True)
    for f in os.listdir(d): os.remove(os.path.join(d, f))
    image.save(os.path.join(d, f"{name}-1024.png"))
    json.dump({"images": [{"filename": f"{name}-1024.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}],
               "info": {"author": "xcode", "version": 1}}, open(os.path.join(d, "Contents.json"), "w"), indent=2)

# id (AppIconCatalog in UmbraKit), icon set, palette. The first one is the main icon.
ICONS = [("navy", "AppIcon", "Navy"), ("ice", "AppIcon-Ice", "Ice"), ("original", "AppIcon-Original", "Original"),
         ("sakura", "AppIcon-Sakura", "Sakura"), ("matcha", "AppIcon-Matcha", "Matcha"),
         ("silver", "AppIcon-Silver", "Silver"), ("eclipse", "AppIcon-Eclipse", "Eclipse"), ("pearl", "AppIcon-Pearl", "Pearl")]

def app_icon(group, pal):
    return svg(recolor(group, pal, ICON_BOOST), ICON_BOX, ICON_BACKS.get(pal, PALETTES[pal][0]))

if __name__ == "__main__":
    group = mark_group()
    for oid, setname, pal in ICONS:
        icon = app_icon(group, pal)
        _iconset(setname, png(icon, 1024, rgb=True))
        _imageset(f"IconPreview-{oid}", [(1, 180)], lambda px, icon=icon: png(icon, px))
        # The see-through mark in this icon's colours, for the startup screen and Profile.
        tinted = svg(recolor(group, pal), MARK_BOX)
        _imageset(f"LogoMark-{oid}", [(2, 480), (3, 720)], lambda px, tinted=tinted: png(tinted, px))
    # Phones that picked Navy before it became the main icon still ask for it by this name.
    _iconset("AppIcon-Navy", png(app_icon(group, "Navy"), 1024, rgb=True))
    main_icon = app_icon(group, ICONS[0][2])
    mark = svg(recolor(group, ICONS[0][2]), MARK_BOX)
    open(os.path.join(D, "app-icon.svg"), "w").write(main_icon)
    open(os.path.join(D, "logo-mark.svg"), "w").write(mark)
    open(os.path.join(D, "wordmark.svg"), "w").write(wordmark_svg())
    open(os.path.join(D, "wordmark-on-black.svg"), "w").write(wordmark_svg(bg=PALETTES["Ice"][0]))
    png(main_icon, 512, rgb=True).save(os.path.join(D, "app-icon-preview.png"))
    wordmark_png(1200, 300).save(os.path.join(D, "wordmark.png"))
    # Dark letters for GitHub's light theme (the README picks one).
    dark = wordmark_svg(fill=PALETTES["Ice"][0])
    open(os.path.join(D, "wordmark-dark.svg"), "w").write(dark)
    Image.open(io.BytesIO(cairosvg.svg2png(bytestring=dark.encode(), output_width=1200, output_height=300))).save(os.path.join(D, "wordmark-dark.png"))
    pts = centerline()
    open(os.path.join(D, "source", "blade-centerline.txt"), "w").write("\n".join(f"({x:.4f}, {y:.4f})," for x, y in pts))
    print("done:", len(pts), "centre-line points")
