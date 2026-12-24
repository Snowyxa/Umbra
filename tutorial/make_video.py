"""Turns the film of the tour into the README video.

  python3 tutorial/make_video.py FILM_FOLDER OUT_FOLDER    makes tutorial.mp4, tutorial.gif and poster.jpg
  python3 tutorial/make_video.py FILM_FOLDER --check       only checks that every shot is there, makes nothing

FILM_FOLDER holds film.mp4, start.txt (the clock when filming began) and tour.log (the "TOUR|" lines).
Texts and lengths: tutorial.json. Your own recordings: clips/<scene>.mp4 or .mov replace that scene.
photos/ holds two real screenshots per shot: they tell where that shot is in the film.
Needs ffmpeg, Pillow and numpy (the check needs none of them)."""
import json, os, re, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
FONTS = os.path.join(ROOT, "Umbra/Resources/Fonts")
PLAN = json.load(open(os.path.join(HERE, "tutorial.json"), encoding="utf-8"))

W, H, FPS = 1920, 1080, 30
PHONE_W, PHONE_H, PHONE_X, PHONE_Y, CORNER = 452, 982, 1260, 49, 62
INK, PAPER, GREY, BLUE = (10, 15, 20), (240, 244, 247), (150, 162, 172), (120, 214, 250)
LEAD = 0.3      # seconds shown before a shot's mark: the simulator needs a moment to open a page anyway
MIX = 0.25      # crossfade between two shots
TAP_DOT = 0.45, 0.05  # the dot shows from .. until, around the moment the tap was logged
MAX_GIF_MB = 8
ENCODE = ["-c:v", "libx264", "-crf", "18", "-preset", "veryfast", "-pix_fmt", "yuv420p", "-r", str(FPS), "-an",
          "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709", "-color_range", "tv"]
TO_VIDEO = "scale=out_color_matrix=bt709:out_range=tv,format=yuv420p"  # the same colours in every piece


def own_clip(scene):
    for ending in (".mp4", ".mov", ".MP4", ".MOV"):
        path = os.path.join(HERE, "clips", scene["id"] + ending)
        if os.path.exists(path):
            return path


def read_tour(folder):
    """Shots {name: seconds after filming began}, taps [(seconds, x, y)], x and y from 0 to 1, the end, and photos {name: seconds}."""
    start = float(open(os.path.join(folder, "start.txt")).read())
    shots, taps, done, photos = {}, [], None, {}
    for line in open(os.path.join(folder, "tour.log"), errors="replace"):
        found = re.search(r"TOUR\|(shot|tap|done|photo)\|(\S+)", line)
        if not found:
            continue
        kind, parts = found[1], found[2].split("|")
        if kind == "shot":
            shots[parts[0]] = float(parts[1]) - start
        elif kind == "photo":
            photos[parts[0]] = float(parts[1]) - start
        elif kind == "tap":
            taps.append((float(parts[0]) - start, float(parts[1]), float(parts[2])))
        else:
            done = float(parts[0]) - start
    return shots, taps, done, photos


def check(shots, taps, done):
    problems = [] if done else ["The tour did not reach its end"]
    marks = sorted(shots.values())
    for scene in PLAN["scenes"]:
        if own_clip(scene):
            continue
        for shot in scene["shots"]:
            at = shots.get(shot["name"])
            if at is None:
                problems.append(f"Shot '{shot['name']}' ({scene['title']}) is missing from the tour")
                continue
            if at < 0:
                problems.append(f"Shot '{shot['name']}' started before the film did")
            following = min([m for m in marks if m > at] + ([done] if done else []), default=None)
            if following and at - LEAD + shot["seconds"] > following:
                problems.append(f"Shot '{shot['name']}' is shorter than {shot['seconds']} s")
    return problems


def ffmpeg(*args):
    run = subprocess.run(["ffmpeg", "-y", "-v", "error", *map(str, args)], capture_output=True, text=True)
    if run.returncode:
        sys.exit("ffmpeg stopped:\n" + run.stderr[-2000:])


def font(name, size):
    from PIL import ImageFont
    return ImageFont.truetype(os.path.join(FONTS, name + ".ttf"), size)


def wrap(draw, text, face, width):
    lines, line = [], ""
    for word in text.split():
        longer = (line + " " + word).strip()
        if line and draw.textlength(longer, font=face) > width:
            lines.append(line)
            line = word
        else:
            line = longer
    return lines + [line]


def film_offset(frames, rate, photos, least):
    """How many seconds the film runs ahead of the real clock during one shot.

    The simulator's camera drops seconds on a busy Mac, at any moment. So look where the film shows the shot's photos.
    frames: small grey pictures of the film. photos: [(real seconds into the film, small grey picture)].
    least: the smallest it can be, from the shot before: lost time never comes back.
    A page stands still, so more than one offset fits. Returns (smallest, largest, how much the film differs from the photos there: 0 is the same, 255 is the opposite)."""
    import numpy as np
    tries = np.arange(least, least + 25, 1 / rate)
    cost = np.full(len(tries), 255.0)
    for n, ahead in enumerate(tries):
        spots = [round((at - ahead) * rate) for at, _ in photos]
        if all(0 <= s < len(frames) for s in spots):
            cost[n] = max(np.abs(frames[s] - photo).mean() for s, (_, photo) in zip(spots, photos))
    fits = cost <= cost.min() + 1.0
    # The first stretch that fits; a page can come back later in the film.
    first = int(np.argmax(fits))
    end = first
    while end + 1 < len(fits) and fits[end + 1]:
        end += 1
    return float(tries[first]), float(tries[end]), float(cost[first:end + 1].max())


def narrow(ranges):
    """One offset per shot. It never goes down, so a later shot can't allow less than an earlier one, and the other way round."""
    lows, highs = [low for low, _ in ranges], [high for _, high in ranges]
    for i in range(1, len(ranges)):
        lows[i] = max(lows[i], lows[i - 1])
    for i in reversed(range(len(ranges) - 1)):
        highs[i] = min(highs[i], highs[i + 1])
    return [(low + max(low, high)) / 2 for low, high in zip(lows, highs)]


def match_film(folder, film, shots, photo_times):
    """The offset of every shot, found with the photos."""
    import numpy as np
    from PIL import Image
    width, height, rate = 113, 245, 10
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", film, "-vf", f"fps={rate},scale={width}:{height}", "-f", "rawvideo",
                          "-pix_fmt", "gray", "-"], capture_output=True, check=True).stdout
    frames = np.frombuffer(raw, np.uint8).reshape(-1, height, width).astype(np.float32)
    names, ranges, bad, least = sorted(shots, key=shots.get), [], [], -1.0
    for name in names:
        photos = []
        for moment in ("early", "late"):
            picture = Image.open(os.path.join(folder, "photos", f"{name}-{moment}.png")).convert("L").resize((width, height), Image.BOX)
            photos.append((photo_times[f"{name}-{moment}"], np.asarray(picture, np.float32)))
        low, high, differs = film_offset(frames, rate, photos, least)
        print(f"Film clock: {name} is {low:.1f} to {high:.1f} s ahead (differs {differs:.1f})")
        if differs > 9:
            bad.append(name)
        else:
            least = low
        ranges.append((low, high))
    if bad:
        sys.exit("The film doesn't show these shots whole, so film again: " + ", ".join(bad))
    return dict(zip(names, narrow(ranges)))


def smooth_box(size, radius, inset=0):
    """A rounded shape with smooth edges, white on black."""
    from PIL import Image, ImageDraw
    big = Image.new("L", (size[0] * 4, size[1] * 4))
    ImageDraw.Draw(big).rounded_rectangle([inset * 4, inset * 4, (size[0] - inset) * 4 - 1, (size[1] - inset) * 4 - 1], radius * 4, fill=255)
    return big.resize(size, Image.LANCZOS)


def scene_card(number, scene):
    from PIL import Image, ImageDraw
    card = Image.new("RGB", (W, H), INK)
    edge = 9
    frame = (PHONE_W + 2 * edge, PHONE_H + 2 * edge)
    card.paste((58, 68, 78), (PHONE_X - edge, PHONE_Y - edge), smooth_box(frame, CORNER + edge))
    card.paste((0, 0, 0), (PHONE_X - edge, PHONE_Y - edge), smooth_box(frame, CORNER + edge - 2, 2))
    draw = ImageDraw.Draw(card)
    title, body = font("Comfortaa-Medium", 104), font("Montserrat-Medium", 44)
    lines = wrap(draw, scene["text"], body, 830)
    y = (H - (170 + 66 * len(lines))) // 2
    draw.text((174, y - 80), scene.get("part", "").upper(), font=font("Montserrat-SemiBold", 34), fill=BLUE)
    draw.text((170, y), scene["title"], font=title, fill=PAPER)
    for i, line in enumerate(lines):
        draw.text((174, y + 170 + i * 66), line, font=body, fill=GREY)
    # Where you are in the video.
    for i in range(len(PLAN["scenes"])):
        draw.rounded_rectangle([174 + i * 58, 960, 174 + i * 58 + 44, 965], 3, fill=BLUE if i == number else (44, 54, 63))
    return card


def end_card(lines):
    """Logo and name in the middle, with lines of (text, font, size, colour) below."""
    from PIL import Image, ImageDraw
    card = Image.new("RGB", (W, H), INK)
    icon = Image.open(os.path.join(ROOT, "design/app-icon-preview.png")).convert("RGBA").resize((240, 240), Image.LANCZOS)
    word = Image.open(os.path.join(ROOT, "design/wordmark.png")).convert("RGBA")
    word = word.resize((440, round(word.height * 440 / word.width)), Image.LANCZOS)
    card.paste(icon, ((W - 240) // 2, 210), smooth_box((240, 240), 54))
    card.paste(word, ((W - 440) // 2, 490), word)
    draw, y = ImageDraw.Draw(card), 490 + word.height + 70
    for text, name, size, colour in lines:
        face = font(name, size)
        for line in wrap(draw, text, face, 1100):
            draw.text((W / 2, y), line, font=face, fill=colour, anchor="ma")
            y += round(size * 1.5)
        y += 24
    return card


def fades(seconds):
    colour = "0x%02x%02x%02x" % INK
    return f"fade=t=in:st=0:d=0.35:color={colour},fade=t=out:st={seconds - 0.35:.3f}:d=0.35:color={colour}"


def still(card, seconds, out, work):
    picture = os.path.join(work, "still.png")
    card.save(picture)
    ffmpeg("-framerate", FPS, "-i", picture, "-vf",
           f"{TO_VIDEO},loop=-1:1,trim=duration={seconds},{fades(seconds)}", *ENCODE, out)


def render_scene(number, scene, film, shots, taps, offsets, out, work):
    """One scene: the card, with the shots playing inside the phone. Returns its length in seconds."""
    card, mask, dot = (os.path.join(work, n) for n in ("card.png", "mask.png", "dot.png"))
    scene_card(number, scene).save(card)
    smooth_box((PHONE_W, PHONE_H), CORNER).save(mask)

    clip = own_clip(scene)
    if clip:
        length = float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", clip],
                                      capture_output=True, text=True, check=True).stdout)
        parts = [(clip, 0, min(length, 15), [])]   # your own clip plays whole, up to 15 s
    else:
        parts = []
        for shot in scene["shots"]:
            begin = max(0, shots[shot["name"]] - LEAD)
            near = [(t - begin, x, y) for t, x, y in taps if begin < t < begin + shot["seconds"] - 0.3]
            parts.append((film, max(0, begin - offsets[shot["name"]]), shot["seconds"], near))

    inputs, graph = [], []
    for i, (source, begin, seconds, near) in enumerate(parts):
        inputs += ["-ss", f"{begin:.3f}", "-t", f"{seconds:.3f}", "-i", source]
        # Any iPhone size fits: fill the phone, cut what sticks out.
        graph.append(f"[{i}:v]scale={PHONE_W}:{PHONE_H}:force_original_aspect_ratio=increase,crop={PHONE_W}:{PHONE_H},setsar=1,"
                 f"fps={FPS},tpad=stop_mode=clone:stop_duration=2,trim=duration={seconds},settb=AVTB[p{i}_0]")
        dots = []
        for at, x, y in near:
            dots.append(f"overlay={round(x * PHONE_W) - 32}:{round(y * PHONE_H) - 32}:"
                        f"enable='between(t,{at - TAP_DOT[0]:.2f},{at + TAP_DOT[1]:.2f})'")
        for n, overlay in enumerate(dots):
            graph.append(f"movie={dot}[d{i}_{n}];[p{i}_{n}][d{i}_{n}]{overlay}[p{i}_{n + 1}]")
        graph.append(f"[p{i}_{len(dots)}]format=yuv420p[p{i}]")
    last, total = "p0", parts[0][2]
    for i, part in enumerate(parts[1:], 1):
        graph.append(f"[{last}][p{i}]xfade=transition=fade:duration={MIX}:offset={total - MIX:.3f}[x{i}]")
        last, total = f"x{i}", total + part[2] - MIX
    n = len(parts)
    graph += [f"[{n + 1}:v]format=gray,loop=-1:1[m]", f"[{last}][m]alphamerge[phone]",
              f"[{n}:v]{TO_VIDEO},loop=-1:1,fps={FPS}[bg]",
              f"[bg][phone]overlay={PHONE_X}:{PHONE_Y}:format=yuv420,trim=duration={total:.3f},{fades(total)}[v]"]
    ffmpeg(*inputs, "-framerate", FPS, "-i", card, "-framerate", FPS, "-i", mask,
           "-filter_complex", ";".join(graph), "-map", "[v]", "-t", f"{total:.3f}", *ENCODE, out)
    return total


def draw_dot(path):
    from PIL import Image, ImageDraw
    big = Image.new("RGBA", (256, 256), PAPER + (0,))
    ImageDraw.Draw(big).ellipse([24, 24, 232, 232], fill=PAPER + (120,), outline=PAPER + (235,), width=12)
    big.resize((64, 64), Image.LANCZOS).save(path)


def make_gif(video, starts, out, work):
    """A short silent preview: the best 2 seconds of every scene. Made smaller until it loads quickly."""
    chosen = "+".join(f"between(t,{s + 1.4:.2f},{s + 3.4:.2f})" for s in starts[:-1])
    chosen += f"+between(t,{starts[-1] + 3.5:.2f},{starts[-1] + 9.5:.2f})"  # the last one is the flying cat
    for width, rate in ((880, 12), (760, 10), (640, 8)):
        ffmpeg("-i", video, "-filter_complex",
               f"select='{chosen}',setpts=N/{FPS}/TB,fps={rate},scale={width}:-2:flags=lanczos,split[a][b];"
               "[a]palettegen=max_colors=128:stats_mode=diff[p];[b][p]paletteuse=dither=none:diff_mode=rectangle", out)
        if os.path.getsize(out) < MAX_GIF_MB * 1e6:
            return


def pictures(folder, out):
    """Screenshots for the README: the photos the tour took."""
    from PIL import Image
    os.makedirs(out, exist_ok=True)
    for name in PLAN["pictures"]:
        photo = Image.open(os.path.join(folder, "photos", name + "-late.png")).convert("RGB")
        photo.resize((600, round(photo.height * 600 / photo.width)), Image.LANCZOS).save(os.path.join(out, name + ".png"), optimize=True)


def main():
    folder = sys.argv[1]
    shots, taps, done, photos = read_tour(folder)
    problems = check(shots, taps, done)
    if problems:
        sys.exit("The tour needs a fix:\n- " + "\n- ".join(problems))
    print(f"All {len(shots)} shots are there.")
    for scene in PLAN["scenes"]:
        if scene.get("own_clip_is_better") and not own_clip(scene):
            print(f"Tip: record '{scene['title']}' on your iPhone (clips/{scene['id']}.mp4): {scene['own_clip_is_better']}.")
    if sys.argv[2] == "--check":
        return
    pictures(folder, sys.argv[2])

    out = sys.argv[2]
    os.makedirs(out, exist_ok=True)
    with tempfile.TemporaryDirectory() as work:
        draw_dot(os.path.join(work, "dot.png"))
        # The simulator only saves a frame when something moves. Even it out first, so cuts land exactly.
        film = os.path.join(work, "film.mp4")
        ffmpeg("-i", os.path.join(folder, "film.mp4"), "-vf",
               f"fps={FPS},scale={PHONE_W}:{PHONE_H}:flags=lanczos,setsar=1", "-crf", "12", "-preset", "veryfast",
               "-pix_fmt", "yuv420p", "-g", FPS, "-an", film)
        offsets = match_film(folder, film, shots, photos)
        pieces, starts, clock = [os.path.join(work, "00.mp4")], [], 3.0
        still(end_card([(PLAN["tagline"], "Montserrat-Medium", 40, GREY)]), 3, pieces[0], work)
        for i, scene in enumerate(PLAN["scenes"]):
            pieces.append(os.path.join(work, f"{i + 1:02}.mp4"))
            starts.append(clock)
            clock += render_scene(i, scene, film, shots, taps, offsets, pieces[-1], work)
        pieces.append(os.path.join(work, "99.mp4"))
        still(end_card([(PLAN["ending"], "Montserrat-SemiBold", 46, PAPER), (PLAN["small_print"], "Montserrat-Medium", 30, GREY)]),
              4, pieces[-1], work)
        listing = os.path.join(work, "list.txt")
        open(listing, "w").write("".join(f"file '{p}'\n" for p in pieces))
        video = os.path.join(out, "tutorial.mp4")
        ffmpeg("-f", "concat", "-safe", 0, "-i", listing, "-c", "copy", "-movflags", "+faststart", video)
        make_gif(video, starts, os.path.join(out, "tutorial.gif"), work)
        ffmpeg("-ss", starts[0] + 2, "-i", video, "-frames:v", 1, "-q:v", 3, os.path.join(out, "poster.jpg"))
    print(f"Video: {clock + 4:.0f} seconds, GIF: {os.path.getsize(os.path.join(out, 'tutorial.gif')) / 1e6:.1f} MB")


if __name__ == "__main__":
    main()
