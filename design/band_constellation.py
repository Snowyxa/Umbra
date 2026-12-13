"""Band as a constellation: star points (unit square, y down) and the lines between them.
Run to preview; with --swift it prints the Swift data used by BandConstellation.swift."""
import sys, math, random
import cairocffi as cairo

# Strap outline, going round the left and bottom of the loop.
OUTER = [(0.19,0.13),(0.05,0.30),(0.03,0.55),(0.12,0.79),(0.31,0.94),(0.55,0.97),(0.80,0.88),(0.95,0.70)]
# Opening of the loop.
INNER = [(0.33,0.28),(0.22,0.45),(0.23,0.66),(0.36,0.80),(0.52,0.77)]
# Sensor pod lying across the top-right, and its clasp.
POD = [(0.325,0.075),(0.435,0.005),(0.835,0.625),(0.725,0.695)]
CLASP = [(0.645,0.571),(0.755,0.501)]

def build():
    stars, lines = [], []
    def add(p, size):
        stars.append((p[0], p[1], size)); return len(stars) - 1
    o = [add(p, s) for p, s in zip(OUTER, [0.6,0.8,0.55,0.9,0.6,0.75,0.6,1.0])]
    i = [add(p, s) for p, s in zip(INNER, [0.5,0.7,0.45,0.65,0.5])]
    p = [add(q, s) for q, s in zip(POD, [1.2,0.8,1.3,0.9])]
    c = [add(q, 0.55) for q in CLASP]
    lines += [(o[k], o[k+1]) for k in range(len(o)-1)]
    lines += [(o[0], p[0]), (o[-1], p[2])]
    lines += [(i[k], i[k+1]) for k in range(len(i)-1)] + [(i[-1], i[0])]
    lines += [(p[0],p[1]),(p[1],p[2]),(p[2],p[3]),(p[3],p[0])]
    lines += [(c[0], c[1])]
    return stars, lines

def preview(path, px=600):
    stars, lines = build()
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, px, px); g = cairo.Context(s)
    g.set_source_rgb(0.055,0.059,0.071); g.paint()
    pad = px*0.08; sc = px - 2*pad
    P = lambda x, y: (pad + x*sc, pad + y*sc)
    g.set_line_width(px/400); g.set_source_rgba(1,1,1,0.28)
    for a, b in lines:
        g.move_to(*P(*stars[a][:2])); g.line_to(*P(*stars[b][:2])); g.stroke()
    random.seed(3)
    for _ in range(40):   # faint background dust
        g.set_source_rgba(1,1,1,random.uniform(0.08,0.22))
        g.arc(*P(random.uniform(-0.05,1.05), random.uniform(-0.05,1.05)), px/500, 0, 2*math.pi); g.fill()
    for x, y, r in stars:
        cx, cy = P(x, y); rad = px/120*r
        glow = cairo.RadialGradient(cx, cy, 0, cx, cy, rad*4)
        glow.add_color_stop_rgba(0,1,1,1,0.35); glow.add_color_stop_rgba(1,1,1,1,0)
        g.set_source(glow); g.arc(cx, cy, rad*4, 0, 2*math.pi); g.fill()
        g.set_source_rgb(1,1,1); g.arc(cx, cy, rad, 0, 2*math.pi); g.fill()
    s.write_to_png(path)

if __name__ == "__main__":
    if "--swift" in sys.argv:
        stars, lines = build()
        print("    static let stars: [Star] = [")
        for x, y, r in stars: print(f"        Star(x: {x}, y: {y}, size: {r}),")
        print("    ]\n    static let lines: [(Int, Int)] = [")
        print("        " + ", ".join(f"({a}, {b})" for a, b in lines))
        print("    ]")
    else:
        preview(sys.argv[1] if len(sys.argv) > 1 else "/tmp/constellation.png")
