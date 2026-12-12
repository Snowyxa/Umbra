"""Generates the Umbra logo mark and app icon as SVG.

Concept: an ink-brush ensō (Zen circle, Japan) around a solar eclipse —
the umbra is the darkest part of a shadow — with a small vermilion seal
carrying 影 ("shadow"). The wordmark uses Roman serif capitals (Europe).

Run: python3 design/make_logo.py  (writes design/*.svg)
"""
import math
import random

INK = "#0E0F12"
PAPER = "#EDE6D6"
VERMILION = "#D9472B"


def smooth(t):
    return t * t * (3 - 2 * t)


def enso_paths(cx, cy, radius, width, seed=7):
    rng = random.Random(seed)
    start = math.radians(-58)          # brush lands top-right
    span = math.radians(318)           # leaves an opening
    steps = 360

    def width_at(t):
        landing = smooth(min(1.0, t / 0.06))           # press down
        lift = 1.0 - smooth(max(0.0, (t - 0.50) / 0.50))  # lift off
        wobble = 1 + 0.10 * math.sin(t * 9.0) + 0.05 * math.sin(t * 23.0 + 1.3)
        return width * (0.55 + 0.45 * landing) * (0.08 + 0.92 * lift) * wobble

    def radius_at(t):
        return radius * (1 + 0.018 * math.sin(t * math.pi * 2.2) - 0.03 * t)

    def point(t, offset):
        a = start - span * t   # counter-clockwise on screen
        r = radius_at(t) + offset
        return cx + r * math.cos(a), cy + r * math.sin(a)

    paths = []
    cap_circle = (point(0, 0), width_at(0) / 2)
    # Main body of the stroke (until the brush starts to run dry).
    body_end = 0.80
    outer, inner = [], []
    for i in range(steps + 1):
        t = body_end * i / steps
        w = width_at(t)
        outer.append(point(t, w / 2))
        inner.append(point(t, -w / 2))
    # Round start cap: the brush presses down.
    w0 = width_at(0)
    cap = []
    a = start
    for k in range(1, 24):
        ang = a + math.pi * k / 24          # half circle behind the start point
        bx, by = point(0, 0)
        cap.append((bx + (w0 / 2) * math.cos(a + math.pi * k / 24 * 1.0) * 1.0,
                    by + (w0 / 2) * math.sin(a + math.pi * k / 24)))
    pts = outer + inner[::-1]
    paths.append(pts)

    # Dry-brush tail: separate strands that thin out and break.
    strands = [(-0.34, 0.985), (-0.10, 0.93), (0.14, 0.965), (0.36, 0.90)]
    for offset_share, end_t in strands:
        o_pts, i_pts = [], []
        n = 120
        t0 = body_end - 0.04
        for i in range(n + 1):
            t = t0 + (end_t - t0) * i / n
            w = width_at(t)
            centre = offset_share * w
            sw = w * 0.30 * (1 - 0.85 * smooth(i / n)) + 0.8
            jitter = rng.uniform(-0.25, 0.25)
            o_pts.append(point(t, centre + sw / 2 + jitter))
            i_pts.append(point(t, centre - sw / 2 + jitter))
        paths.append(o_pts + i_pts[::-1])
    return paths, cap_circle


def path_d(points):
    head = "M{:.2f},{:.2f} ".format(*points[0])
    body = " ".join("L{:.2f},{:.2f}".format(x, y) for x, y in points[1:])
    return head + body + " Z"


def mark_group(cx, cy, scale, background):
    """The ensō, eclipse and seal, drawn around (cx, cy). `background` hides the moon."""
    radius = 300 * scale
    parts = []
    paths, ((capx, capy), capr) = enso_paths(cx, cy, radius, 64 * scale)
    for pts in paths:
        parts.append(f'<path d="{path_d(pts)}" fill="{PAPER}"/>')
    parts.append(f'<circle cx="{capx:.2f}" cy="{capy:.2f}" r="{capr:.2f}" fill="{PAPER}"/>')
    # Eclipse: a bright sun disc with the moon's shadow covering most of it.
    sun_r = 132 * scale
    parts.append(f'<circle cx="{cx - 6*scale:.2f}" cy="{cy + 4*scale:.2f}" r="{sun_r:.2f}" fill="{PAPER}"/>')
    parts.append(f'<circle cx="{cx + 30*scale:.2f}" cy="{cy - 6*scale:.2f}" r="{sun_r * 1.0:.2f}" fill="{background}"/>')
    # Vermilion seal in the gap of the ring.
    s = 104 * scale
    sx, sy = cx + 205 * scale, cy - 300 * scale
    parts.append(f'<rect x="{sx:.2f}" y="{sy:.2f}" width="{s:.2f}" height="{s:.2f}" rx="{s*0.08:.2f}" fill="{VERMILION}"/>')
    parts.append(
        f'<text x="{sx + s/2:.2f}" y="{sy + s*0.78:.2f}" font-family="Noto Serif CJK JP" font-weight="700" '
        f'font-size="{s*0.74:.2f}" text-anchor="middle" fill="{PAPER}">影</text>'
    )
    return "\n  ".join(parts)


def app_icon():
    size = 1024
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" viewBox="0 0 {size} {size}">
  <rect width="{size}" height="{size}" fill="{INK}"/>
  {mark_group(500, 540, 1.0, INK)}
</svg>
'''


def logo_mark():
    """Transparent mark for use inside the app (on the ink background)."""
    size = 800
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" viewBox="0 0 {size} {size}">
  {mark_group(392, 428, 1.0, INK)}
</svg>
'''


def lockup():
    """Mark plus the Roman-capital wordmark, for the README."""
    w, h = 1600, 640
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">
  <rect width="{w}" height="{h}" fill="{INK}"/>
  {mark_group(330, 345, 0.82, INK)}
  <text x="720" y="378" font-family="Crimson Text" font-weight="600" font-size="150" letter-spacing="34" fill="{PAPER}">UMBRA</text>
  <rect x="726" y="420" width="660" height="2" fill="{VERMILION}"/>
  <text x="726" y="478" font-family="Crimson Text" font-style="italic" font-size="40" letter-spacing="6" fill="#8E8A80">know your shadow</text>
</svg>
'''


if __name__ == "__main__":
    import pathlib
    here = pathlib.Path(__file__).parent
    (here / "app-icon.svg").write_text(app_icon())
    (here / "logo-mark.svg").write_text(logo_mark())
    (here / "logo-lockup.svg").write_text(lockup())
    print("wrote", [p.name for p in here.glob("*.svg")])
