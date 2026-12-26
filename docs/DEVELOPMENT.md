# Building and changing Umbra

## What's where

- `UmbraKit/`: all the logic (band messages, formulas, raw archive). Every file is tested.
- `Umbra/`: the screens, Bluetooth and storage.
- `RecipeKit/`: the Kitchen logic. Tested too.
- `UmbraShare/`: the Share extension (one more app slot). `UmbraWidget/`: the widget (another one).
  `Shared/`: what they share with the app.
- `UmbraUITests/`: the walks through the real app.
- `design/`: logo, the Coach's animals and a second, separate version of the basic formulas in Python.
- `docs/`: this file, how the numbers are made, name and logo rules, and whose work Umbra builds on.
- `scripts/`: small helpers for CI, the exercise figures and the README video.
- `project.yml`: the Xcode project, made by XcodeGen. `project-uitests.yml`: the same without the AI engine.

## CI/CD: from push to phone

Every push to `main` runs all of this at once. **Only when everything is green** the new version goes to
SideStore, so a version that fails a test never reaches your phone.

| Check | What it proves |
|---|---|
| Logic tests (Linux; every Monday also on a Mac) | Every formula, message and decision, also with thousands of random broken Bluetooth packets |
| Screen test (iPhone simulator) | Umbra starts and every tab opens. One walk (`SmokeUITests`) |
| Build Umbra.ipa | The real app, AI engine included |

- **All screen tests:** the 14 deeper walks (open, connect, save), split over three Macs at the same time, run at night when something changed, every Monday and
  by hand (Actions → CI → Run workflow). They don't hold up an update, so look at a red night before the next one.
- **Try branches:** push to `try/something` and every test runs, but nothing is published. For big changes, before they go to `main`.
- **Results:** GitHub → Actions → the run. Failures are listed first, with the reason and the slowest steps.
- **"Cancelled" without starting:** GitHub had no free Mac. `retry.yml` asks again, up to 5 times,
  until there is one.
- **Release notes:** the newest part of `WHATS_NEW.md` is what SideStore shows. Add a part on top with every change you can notice.
- **README:** `scripts/check_readme.sh` stops the release when the README hasn't been checked against that newest part.
- **Beta:** every version is a beta (0.1.N) until 1.0.
- **Go back a version:** SideStore keeps the last 5 in its list (or GitHub → Releases).
- **Adding a test:** numbers and texts belong in `UmbraKit`/`RecipeKit` tests (milliseconds). A screen test
  only when it's about opening, tapping or saving.
- **A new exercise, gym lift or stretch** needs a figure: one line in `FigureLibrary.swift`, or the logic tests fail.
  An exercise only moves when it's in `MovingPictures.swift`.
  `python scripts/draw_figures.py out.png [id]` draws it, so you can check the pose without a Mac.
- **Keeping it fast:** in a screen test every look at the screen costs about a second, so use the helpers in
  `UmbraUITestCase` (`appears`, `open`, `tapScrolling`, `identifiersOnScreen`).
- Changes to only text, `docs/` or `design/` don't start CI: nothing in the app changed.
- The screen tests use `project-uitests.yml`: the same app without the AI engine, which took half an hour to compile.

## Security

- Links from outside are only opened over https on the public internet, never on your home network,
  with a size limit and a check on every redirect. Pictures must really be pictures.
- The AI engine and its helpers are locked to exact versions (`Package.resolved`), build tools to a checksum or commit.
- Build jobs can only read this repo; only the release step may write.
- Files made for sharing are removed at the next start.
- The repo is public: never commit band exports, day files, logs or backups (`.gitignore` blocks them).

## Something wrong?

Profile → Troubleshooting → Export error log, and send the file.

## The README video

Record your iPhone's screen, set the scenes at the top of `scripts/make_video.py` and run it. It takes a few seconds.
