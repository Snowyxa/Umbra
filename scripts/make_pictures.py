"""Makes the exercise pictures in Umbra/Resources/Moves.

    git clone https://github.com/everkinetic/data everkinetic      (drawings, CC BY-SA 4.0)
    npm pack react-native-body-highlighter@3.2.0 && tar xzf *.tgz  (muscle map, MIT; unpacks to package/)
    pip install pillow cairosvg
    python scripts/make_pictures.py everkinetic package

Which exercise gets which drawing is in UmbraKit's ExerciseArt.swift. Needs Node to read the muscle shapes.
"""
import io
import json
import re
import subprocess
import sys
from pathlib import Path

import cairosvg
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "Umbra/Resources/Moves"
# The muscle map's names for Umbra's body parts.
AREAS = {"neck": ["neck"], "shoulders": ["deltoids"], "chest": ["chest"], "upperBack": ["upper-back", "trapezius"],
         "lowerBack": ["lower-back"], "hips": ["adductors"], "glutes": ["gluteal"], "hamstrings": ["hamstring"],
         "quads": ["quadriceps"], "calves": ["calves"], "ankles": ["ankles", "tibialis"], "wrists": ["forearm"],
         "core": ["abs", "obliques"]}


def save_white(alpha, path):
    """White with the shape in the transparency, so the app can give it any color."""
    Image.merge("LA", (Image.new("L", alpha.size, 255), alpha)).save(path, optimize=True)


def drawings(everkinetic):
    source = (ROOT / "UmbraKit/Sources/UmbraKit/Training/ExerciseArt.swift").read_text()
    table = source.split("static let drawings", 1)[1].split("\n    ]", 1)[0]
    listed = {e["id"]: e["png"] for e in json.loads((everkinetic / "dist/exercises.json").read_text())}
    for number in sorted(set(re.findall(r': "(\d{4})"', table))):
        frames = []
        for name in listed[number]:
            image = Image.open(everkinetic / "dist" / name).convert("RGBA")
            white = Image.new("RGBA", image.size, (255, 255, 255, 255))
            white.alpha_composite(image)
            frames.append(white.convert("L").point(lambda value: 255 - value))
        # Both poses on one square, standing on the same floor, so the picture doesn't jump.
        side = max(max(frame.size) for frame in frames)
        height = max(frame.height for frame in frames)
        for pose, ink in enumerate(frames, 1):
            square = Image.new("L", (side, side), 0)
            square.paste(ink, ((side - ink.width) // 2, (side - height) // 2 + height - ink.height))
            save_white(square.resize((480, 480), Image.LANCZOS), OUT / f"move-{number}-{pose}.png")


def muscle_map(package):
    """The whole body once, and each body part on its own to lay over it."""
    read = "process.stdout.write(JSON.stringify(require(process.argv[1])[process.argv[2]]))"
    for side, name, box in (("front", "bodyFront", "0 0 724 1448"), ("back", "bodyBack", "724 0 724 1448")):
        asset = (package / "dist/assets" / f"{name}.js").resolve()
        shapes = {}
        for muscle in json.loads(subprocess.check_output(["node", "-e", read, str(asset), name])):
            shapes.setdefault(muscle["slug"], []).extend(path for group in muscle["path"].values() for path in group)
        layers = {f"body-{side}": [path for paths in shapes.values() for path in paths]}
        for area, slugs in AREAS.items():
            paths = [path for slug in slugs for path in shapes.get(slug, [])]
            if paths:
                layers[f"body-{side}-{area}"] = paths
        for layer, paths in layers.items():
            body = "".join(f'<path d="{d}"/>' for d in paths)
            svg = f'<svg xmlns="http://www.w3.org/2000/svg" width="362" height="724" viewBox="{box}">{body}</svg>'
            image = Image.open(io.BytesIO(cairosvg.svg2png(bytestring=svg.encode()))).convert("RGBA")
            save_white(image.getchannel("A"), OUT / f"{layer}.png")


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    drawings(Path(sys.argv[1]))
    muscle_map(Path(sys.argv[2]))
    print(f"{len(list(OUT.glob('*.png')))} pictures in {OUT}")
