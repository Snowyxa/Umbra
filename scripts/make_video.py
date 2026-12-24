"""Makes the README video from a screen recording of your iPhone.

    pip install pillow imageio-ffmpeg
    python scripts/make_video.py recording.mp4

Record with demo data or cover your own numbers: the repo is public. Then say below which seconds to show.
Writes docs/video.mp4 and docs/video.gif."""
import os, subprocess, sys, tempfile
from imageio_ffmpeg import get_ffmpeg_exe
from PIL import Image, ImageDraw, ImageFont

SCENES = [  # from second, to second, title, text
    (0, 3, "Your day", "Sleep, recovery and strain in three rings."),
    (3, 7, "Coach", "Ask about your day or your week."),
]
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
INK, PAPER, GREY = (10, 15, 20), (240, 244, 247), (150, 162, 172)
PHONE = (452, 982)


def ffmpeg(*args):
    subprocess.run([get_ffmpeg_exe(), "-y", "-v", "error", *map(str, args)], check=True)


def card(title, text, path):
    """The background, see-through where the phone goes. Without a title: the logo."""
    image = Image.new("RGBA", (1920, 1080), INK + (255,))
    draw = ImageDraw.Draw(image)
    if title:
        def font(name, size): return ImageFont.truetype(f"{ROOT}/Umbra/Resources/Fonts/{name}.ttf", size)
        draw.text((170, 410), title, font=font("Comfortaa-Medium", 104), fill=PAPER)
        draw.text((174, 580), text, font=font("Montserrat-Medium", 40), fill=GREY)
        draw.rounded_rectangle((1251, 40, 1721, 1040), 71, fill=(58, 68, 78))
        draw.rounded_rectangle((1260, 49, 1260 + PHONE[0], 49 + PHONE[1]), 62, fill=(0, 0, 0, 0))
    else:
        for name, width, y in (("app-icon-preview", 240, 330), ("wordmark", 440, 620)):
            logo = Image.open(f"{ROOT}/design/{name}.png").convert("RGBA")
            logo = logo.resize((width, logo.height * width // logo.width), Image.LANCZOS)
            image.alpha_composite(logo, ((1920 - width) // 2, y))
    image.save(path)


def main(recording):
    with tempfile.TemporaryDirectory() as work:
        parts = []
        for begin, end, title, text in [(0, 2, "", ""), *SCENES, (0, 2, "", "")]:
            picture, part = f"{work}/card.png", f"{work}/{len(parts)}.mp4"
            card(title, text, picture)
            fade = f"fade=in:d=0.3,fade=out:st={end - begin - 0.3}:d=0.3"
            ffmpeg("-ss", begin, "-t", end - begin, "-i", recording, "-loop", 1, "-i", picture, "-filter_complex",
                   f"[0:v]scale={PHONE[0]}:{PHONE[1]}:force_original_aspect_ratio=increase,crop={PHONE[0]}:{PHONE[1]},"
                   f"pad=1920:1080:1260:49,fps=30,tpad=stop_mode=clone:stop_duration=9[phone];[phone][1:v]overlay,{fade},format=yuv420p",
                   "-t", end - begin, "-an", part)
            parts.append(part)
        with open(f"{work}/list.txt", "w") as file:
            file.writelines(f"file '{part}'\n" for part in parts)
        video, preview = f"{ROOT}/docs/video.mp4", f"{ROOT}/docs/video.gif"
        ffmpeg("-f", "concat", "-safe", 0, "-i", f"{work}/list.txt", "-c", "copy", "-movflags", "+faststart", video)
        ffmpeg("-i", video, "-vf", "fps=10,scale=760:-2,split[a][b];[a]palettegen=max_colors=96[p];[b][p]paletteuse=dither=none", preview)


if __name__ == "__main__":
    main(sys.argv[1])
