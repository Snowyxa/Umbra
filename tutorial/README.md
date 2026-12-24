# The README video

A robot taps through the app with demo data and films it. The film gets titles and a phone frame.

## Make a new one

Push a branch called `try/video-1` (any name after `try/video`). About half an hour later the new video and
screenshots are on the branch `tutorial-media`, and the README shows the video by itself.

Or by hand: GitHub → **Actions** → **Tutorial video** → **Run workflow**:

1. **check**: does the robot still find every screen? Makes no video.
2. **preview**: makes the video. Download it at the bottom of the run and watch it.
3. **publish**: shows the newest preview in the README.

The screenshots in the README are copies in `docs/images`.

## Two scenes are better from your iPhone

The simulator has no band and no real Umbra AI. So before **preview**:

1. Switch on **demo data** in Umbra (this repo is public).
2. Record the screen for about 8 seconds: once in Health, once in the Coach.
3. Name them `health.mp4` and `coach.mp4` (`.mov` works too) and upload them to `tutorial/clips/`.

Without them the video still works, with the simulator's version. Any other scene can be replaced the same way.

## Changing things

| I want to change | File |
|---|---|
| Titles, sentences, order, seconds | `tutorial.json` |
| What the robot taps | `../UmbraUITests/TutorialTour.swift` |
| How the video looks | `make_video.py` |

**A new feature:** add a `shot("name")` to the tour, and a scene with that name to `tutorial.json`. Then run **check**.
