# The README video

A ready-made machine that films Umbra and turns it into a video. **Nothing runs by itself.**

```
robot taps through the app  →  film gets titles and a phone frame  →  you watch it  →  it goes in the README
          check / preview                    preview                     you                 publish
```

## At the release

GitHub → **Actions** → **Tutorial video** → **Run workflow**, and pick:

1. **check**: does the robot still find every screen? Makes no video.
2. **preview**: makes the video. Download it at the bottom of the run and watch it.
3. **publish**: puts the newest preview in the README, where the four pictures are now. Fill in the version. It refuses anything below 1.0.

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
