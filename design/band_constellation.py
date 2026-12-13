"""The band as dots: outlines traced from a photo of a WHOOP 5.0 on its strap,
smoothed and dotted at an even spacing. Coordinates are photo pixels; the script
normalises them to a unit square. Run to preview; --swift prints the Swift data."""
import sys, math
import cairocffi as cairo

# Each shape: (points, closed, brightness)
SHAPES = {
    "strap outline": ([(4,330),(10,200),(45,110),(110,70),(200,55),(300,52),(400,60),(480,80),(552,112),
                       (640,270),(745,470),(770,540),(762,592),(742,640),(748,710),(728,785),(685,852),
                       (615,903),(520,937),(420,947),(320,935),(220,898),(130,838),(60,758),(18,670),(4,520)], True, 0.75),
    "wrist opening": ([(268,196),(236,270),(214,360),(205,460),(210,560),(236,650),(300,750),(352,822),(392,870),(425,880),
                       (462,848),(496,770),(500,690),(476,630),(430,580),(380,440),(330,320)], True, 0.55),
    "sensor": ([(258,128),(278,102),(310,99),(334,122),(420,320),(510,522),(506,568),(480,590),(448,578),
                (350,360),(260,160)], True, 1.0),
    "clasp": ([(512,462),(640,465),(742,469),(764,500),(768,540),(760,580),(738,592),(640,590),(514,586)], False, 0.9),
}
SPACING = 21  # photo pixels between dots

def catmull(points, closed, steps=24):
    pts = points + points[:3] if closed else [points[0]] + points + [points[-1]]
    out = []
    n = len(points) if closed else len(points) - 1
    for i in range(n):
        p0, p1, p2, p3 = pts[i], pts[i+1], pts[i+2], pts[i+3]
        for s in range(steps):
            t = s / steps; t2, t3 = t*t, t*t*t
            out.append(tuple(0.5*((2*p1[k]) + (-p0[k]+p2[k])*t + (2*p0[k]-5*p1[k]+4*p2[k]-p3[k])*t2
                                  + (-p0[k]+3*p1[k]-3*p2[k]+p3[k])*t3) for k in range(2)))
    return out

def even(curve, gap, closed):
    if closed: curve = curve + [curve[0]]
    dots, carry = [curve[0]], 0.0
    for a, b in zip(curve, curve[1:]):
        seg = math.dist(a, b); d = gap - carry
        while d <= seg:
            t = d / seg; dots.append((a[0]+(b[0]-a[0])*t, a[1]+(b[1]-a[1])*t)); d += gap
        carry = (carry + seg) % gap if seg else carry
        carry = seg - (d - gap)
    if closed and math.dist(dots[-1], dots[0]) < gap*0.6: dots.pop()
    return dots

def build():
    raw = []
    for name, (pts, closed, bright) in SHAPES.items():
        curve = catmull([(x, y) for x, y in pts], closed)
        for i, (x, y) in enumerate(even(curve, SPACING, closed)):
            size = bright * (1.25 if i % 5 == 0 else 0.8 if i % 2 else 1.0)
            raw.append((x, y, size))
    xs = [d[0] for d in raw]; ys = [d[1] for d in raw]
    side = max(max(xs)-min(xs), max(ys)-min(ys))
    ox = min(xs) - (side - (max(xs)-min(xs)))/2; oy = min(ys) - (side - (max(ys)-min(ys)))/2
    return [((x-ox)/side, (y-oy)/side, s) for x, y, s in raw]

def preview(path, px=600):
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, px, px); g = cairo.Context(s)
    g.set_source_rgb(0.055,0.059,0.071); g.paint()
    pad = px*0.06; sc = px - 2*pad
    for x, y, r in build():
        cx, cy = pad + x*sc, pad + y*sc; rad = px/260*r
        glow = cairo.RadialGradient(cx, cy, 0, cx, cy, rad*3.5)
        glow.add_color_stop_rgba(0,1,1,1,0.3*r); glow.add_color_stop_rgba(1,1,1,1,0)
        g.set_source(glow); g.arc(cx, cy, rad*3.5, 0, 2*math.pi); g.fill()
        g.set_source_rgba(1,1,1,0.55+0.45*min(1,r)); g.arc(cx, cy, rad, 0, 2*math.pi); g.fill()
    s.write_to_png(path)

if __name__ == "__main__":
    if "--swift" in sys.argv:
        dots = build()
        print("    static let dots: [Dot] = [")
        for x, y, r in dots: print(f"        Dot(x: {x:.4f}, y: {y:.4f}, size: {r:.2f}),")
        print("    ]")
    else:
        preview(sys.argv[1] if len(sys.argv) > 1 else "/tmp/constellation.png")
        print(len(build()), "dots")
