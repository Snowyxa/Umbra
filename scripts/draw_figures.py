"""Draws the figures of UmbraKit's FigureLibrary in one picture, to check poses without a Mac.

    python scripts/draw_figures.py out.png [id ...]

The maths is the same as in Figure.swift. Needs Pillow.
"""
import math, re, sys, pathlib
from PIL import Image, ImageDraw

ROOT = pathlib.Path(__file__).resolve().parent.parent
TEXT = (ROOT / "UmbraKit/Sources/UmbraKit/Training/FigureLibrary.swift").read_text(encoding="utf-8")
THIGH, SHIN, TORSO, UPPER, FORE, FOOT = .44, .42, .50, .29, .27, .17
FAR = dict(a="b", l="r", f="g", E="D", K="J")

def parse():
    figures = {}
    for line in TEXT.split('"""')[1].strip().splitlines():
        line = line.strip()
        if " = " in line:
            name, other = line.split(" = "); figures[name] = figures[other]; continue
        head, props, poses = [part.strip() for part in line.split("|")]
        name, view = head.split()
        frames, pose = [], dict(t=[0], n=[0], c=[0], f=[0], g=[0])
        for text in poses.split(">"):
            pose = dict(pose); pose["s"] = [.9]
            for token in text.split():
                pose_set(pose, token[0], [float(v) for v in token[1:].split(",")], "front" in view)
            frames.append(pose)
        figures[name] = dict(view=view, props=split_props(props), frames=frames)
    return figures

def worked_areas():
    """The first two body parts of every exercise and stretch: those light up."""
    text = "".join((ROOT / f"UmbraKit/Sources/UmbraKit/Training/{n}.swift").read_text(encoding="utf-8") for n in ("Workouts", "CareMovements", "Stretches"))
    return {i: [a.strip(" .") for a in areas.split(",")][:2] for i, areas in re.findall(r'^\s+[ms]\("([\w-]+)".*?\[([^\]]*)\],$', text, re.M)}

def split_props(text):
    return [p.split() for p in re.split(r",\s+", text) if p.strip()]

def rotate(x, y, degrees):
    a = math.radians(degrees); return x * math.cos(a) + y * math.sin(a), -x * math.sin(a) + y * math.cos(a)

def shoulder(pose, front, side):
    dx, dy = rotate(side * .17 if front else 0, TORSO, pose["t"][0])
    return pose["h"][0] + dx, pose["h"][1] + dy

def pose_set(pose, key, v, front):
    if key in "AB":
        near, far = shoulder(pose, front, 1), shoulder(pose, front, -1)
        if key == "A": pose["a"] = [near[0] + v[0], near[1] + v[1]]
        pose["b"] = [far[0] + v[0], far[1] + v[1]]
        return
    pose[key] = v
    if key in FAR: pose[FAR[key]] = v

def mix(p, q, k):
    out = {}
    for key in p:
        if key in q and len(p[key]) == len(q[key]): out[key] = [x + (y - x) * k for x, y in zip(p[key], q[key])]
    return out

def bend(root, target, first, second, sign):
    dx, dy = target[0] - root[0], target[1] - root[1]
    d = max(1e-6, math.hypot(dx, dy)); reach = min(max(d, abs(first - second) + .001), first + second - .001)
    ux, uy = dx / d, dy / d
    along = (first ** 2 - second ** 2 + reach ** 2) / (2 * reach); out = math.sqrt(max(0, first ** 2 - along ** 2))
    def joint(s): return root[0] + ux * along - uy * out * s, root[1] + uy * along + ux * out * s
    end = root[0] + ux * reach, root[1] + uy * reach
    return joint, end

def solve(pose, front):
    j = {}
    hip = pose["h"]
    for side, hand, elbow, foot, knee, angle in ((1, "a", "E", "l", "K", "f"), (-1, "b", "D", "r", "J", "g")):
        s = shoulder(pose, front, side)
        dx, dy = rotate(side * .09 if front else 0, 0, pose["t"][0]); h = hip[0] + dx, hip[1] + dy
        for root, target, given, first, second, usual in ((s, hand, elbow, UPPER, FORE, -1), (h, foot, knee, THIGH, SHIN, 1)):
            if given in pose: mid, end = tuple(pose[given]), tuple(pose[target])
            else:
                joint, end = bend(root, pose[target], first, second, 1)
                mid = max(joint(1), joint(-1), key=lambda p: p[0] * side) if front else joint(usual)
            j[target], j[target + "m"], j[target + "0"] = end, mid, root
        a = math.radians(pose[angle][0])
        e = j[foot]
        j[foot + "t"] = (e[0] + side * .07, e[1] - .05) if front else (e[0] + FOOT * math.cos(a), e[1] - .03 * math.cos(a) + FOOT * math.sin(a))
    mid = rotate(-pose["c"][0], TORSO / 2, pose["t"][0]); top = rotate(0, TORSO, pose["t"][0])
    j["h"] = tuple(hip); j["m"] = hip[0] + mid[0] * 1, hip[1] + mid[1]; j["s"] = hip[0] + top[0], hip[1] + top[1]
    neck = rotate(0, .25, pose["t"][0] + pose["n"][0]); j["o"] = j["s"][0] + neck[0], j["s"][1] + neck[1]
    j["k"] = j["lm"]
    return j

def draw(figure, k, size=300, areas=()):
    front = "front" in figure["view"]
    scale = 3
    im = Image.new("RGB", (size * scale, size * scale), "#0F171D"); d = ImageDraw.Draw(im)
    pts = [p for f in figure["frames"] for key, p in solve(f, front).items()]
    x0, x1 = min(p[0] for p in pts) - .14, max(p[0] for p in pts) + .14
    y0, y1 = min(0, min(p[1] for p in pts)), max(p[1] for p in pts) + .14
    side = max(x1 - x0, y1 - y0 + .1, 1.5); cx = (x0 + x1) / 2
    base = -.05 if side == y1 - y0 + .1 else (y0 + y1) / 2 - side / 2 if "mat" in figure["view"] else -(side - (y1 - y0)) * .35 - .05
    u = size * scale / side
    def P(p): return (p[0] - cx) * u + size * scale / 2, size * scale - (p[1] - base) * u
    def limb(p, q, w1, w2, color):
        (a, b), (c, e) = P(p), P(q); r1, r2 = w1 * u / 2, w2 * u / 2
        d.ellipse((a - r1, b - r1, a + r1, b + r1), fill=color); d.ellipse((c - r2, e - r2, c + r2, e + r2), fill=color)
        L = math.hypot(c - a, e - b)
        if L > 1:
            nx, ny = -(e - b) / L, (c - a) / L
            d.polygon([(a + nx * r1, b + ny * r1), (c + nx * r2, e + ny * r2), (c - nx * r2, e - ny * r2), (a - nx * r1, b - ny * r1)], fill=color)
    LINE, PROP, NEARC, FARC, ACC = "#2B3B45", "#33454F", "#EAF4F8", "#6D7F89", "#7FE0FF"
    if "mat" in figure["view"]: d.rounded_rectangle((*P((cx - .62, y1 + .02)), *P((cx + .62, -.02))), 30, fill="#17222A")
    else: d.line((*P((cx - side / 2, 0)), *P((cx + side / 2, 0))), fill=LINE, width=4)
    n = len(figure["frames"]); position = k * (n - 1); i = min(int(position), max(0, n - 2))
    pose = mix(figure["frames"][i], figure["frames"][min(i + 1, n - 1)], position - i); j = solve(pose, front)
    def point(t): return j[t] if t in j else tuple(float(v) for v in t.split(","))
    front_props = []
    for prop in figure["props"]:
        kind, args = prop[0], prop[1:]
        if kind in ("bench", "box"):
            a, b, h = map(float, args)
            if kind == "box": d.rounded_rectangle((*P((a, h)), *P((b, 0))), 10, fill=PROP)
            else:
                d.rounded_rectangle((*P((a, h)), *P((b, h - .09))), 14, fill=PROP)
                for x in (a + .1, b - .1): limb((x, h - .06), (x, .03), .04, .04, PROP)
        elif kind == "wall":
            x = float(args[0]); w = .06 if x > 0 else -.06
            d.rectangle((min(P((x, 0))[0], P((x + w, 0))[0]), P((0, y1))[1], max(P((x, 0))[0], P((x + w, 0))[0]), P((0, 0))[1]), fill=PROP)
        elif kind == "post": limb((float(args[0]) + .06, 0), (float(args[0]) + .06, y1), .07, .07, PROP)
        elif kind == "bar": limb((float(args[0]), float(args[1])), (float(args[0]), float(args[1])), .09, .09, "#8A9BA4")
        elif kind == "rail": limb((float(args[0]), float(args[2])), (float(args[1]), float(args[2])), .05, .05, "#8A9BA4")
        else: front_props.append((kind, args))
    lit = lambda *names: any(n in areas for n in names)
    def side(arm, leg, plain, glow):
        limb(j[leg + "0"], j[leg + "m"], .17, .115, glow if lit("quads", "hamstrings") else plain)
        limb(j[leg + "m"], j[leg], .11, .07, glow if lit("calves", "ankles") else plain); limb(j[leg], j[leg + "t"], .07, .05, plain)
        limb(j[arm + "0"], j[arm + "m"], .11, .085, glow if lit("shoulders") else plain); limb(j[arm + "m"], j[arm], .08, .06, glow if lit("wrists") else plain)
    side("b", "r", NEARC if front else FARC, ACC if front else "#40707F")
    if front: limb(j["a0"], j["b0"], .13, .13, NEARC)
    last = None
    for step in range(17):
        t = step / 16; p = tuple((1 - t) ** 2 * h + 2 * t * (1 - t) * (2 * m - (h + s) / 2) + t * t * s for h, m, s in zip(j["h"], j["m"], j["s"])); w = .19 + .05 * t + (.05 if front else 0)
        glow = lit("chest", "upperBack") if t > .55 else lit("core", "lowerBack") if t > .15 else lit("hips", "glutes")
        if last: limb(last[0], p, last[1], w, ACC if glow else NEARC)
        last = p, w
    limb(j["s"], j["o"], .09, .08, ACC if lit("neck") else NEARC); limb(j["o"], j["o"], .23, .23, NEARC)
    side("a", "l", NEARC, ACC)
    for kind, args in front_props:
        p = point(args[0])
        if kind == "band": limb(p, point(args[1]), .025, .025, "#E2B04A")
        elif kind == "pole": limb(p, point(args[1]), .045, .045, "#8A9BA4")
        elif kind == "ball": limb(p, p, .24, .24, "#8A9BA4")
        elif kind == "kb": limb((p[0], p[1] - .12), (p[0], p[1] - .12), .19, .19, "#8A9BA4"); limb(p, (p[0], p[1] - .1), .05, .08, "#8A9BA4")
        elif kind in ("plate", "trap"): limb(p, p, .42 if kind == "trap" else .3, .42 if kind == "trap" else .3, "#8A9BA4"); limb(p, p, .06, .06, "#0F171D")
        else:
            limb((p[0] - .1, p[1]), (p[0] + .1, p[1]), .04, .04, "#8A9BA4")
            for x in (-.1, .1): limb((p[0] + x, p[1] - .03), (p[0] + x, p[1] + .03), .07, .07, "#8A9BA4")
    return im.resize((size, size), Image.LANCZOS)

if __name__ == "__main__":
    figures, areas = parse(), worked_areas(); names = sys.argv[2:] or list(figures)
    size, columns = 190, 8
    rows = math.ceil(len(names) * 2 / columns)
    sheet = Image.new("RGB", (columns * size, rows * (size + 16)), "#0B1218"); pen = ImageDraw.Draw(sheet)
    for index, name in enumerate(names):
        for half, k in enumerate((0, 1)):
            n = index * 2 + half; x, y = n % columns * size, n // columns * (size + 16)
            sheet.paste(draw(figures[name], k, size - 4, areas.get(name, ())), (x + 2, y + 14)); pen.text((x + 4, y + 1), name if half == 0 else "", fill="white")
    sheet.save(sys.argv[1]); print(len(names), "figures")
