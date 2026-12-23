"""Puts the video in the README, in place of the pictures between the two "tutorial" markers. Usage: update_readme.py VERSION
Running it again replaces the old one. Everything outside the markers stays as it is."""
import os, re, sys

here = os.path.dirname(os.path.abspath(__file__))
readme = os.path.join(here, "..", "README.md")
repo = os.environ.get("GH_REPO", "Snowyxa/Umbra")
video = f"https://github.com/{repo}/blob/tutorial-media/tutorial.mp4"
# The version at the end makes GitHub load the new picture instead of an old copy.
gif = f"https://raw.githubusercontent.com/{repo}/tutorial-media/tutorial.gif?v={sys.argv[1]}"

section = f"""<!-- tutorial:start -->
<p align="center">
  <a href="{video}"><img src="{gif}" alt="A short tour of Umbra" width="880"></a>
</p>
<p align="center"><a href="{video}">Watch the full video</a><br><sub>Demo data, no sound.</sub></p>
<!-- tutorial:end -->"""

text = open(readme, encoding="utf-8").read()
new, count = re.subn(r"<!-- tutorial:start.*?<!-- tutorial:end -->", lambda _: section, text, flags=re.S)
if count != 1:
    sys.exit("README.md needs one <!-- tutorial:start --> and one <!-- tutorial:end -->")
open(readme, "w", encoding="utf-8").write(new)
