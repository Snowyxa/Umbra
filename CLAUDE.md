# Working on Umbra

## With every change someone can notice

1. Add a part on top of `WHATS_NEW.md` (plain words, what changed for the user).
2. Update `README.md`:
   - New, removed or renamed big feature: change the "What it does" list.
   - Small change or fix: leave the text alone.
   - Always set `<!-- covers: ... -->` to the title of the newest `WHATS_NEW.md` part.
   - Home, Sleep, Health, Training, Coach or Kitchen looks clearly different: replace its picture in `docs/images`
     (600 px wide, demo data, from the branch `tutorial-media`, see `tutorial/README.md`).
3. Formulas, syncing or storage changed: `docs/HOW_IT_WORKS.md`. Tests, CI or releases: `docs/DEVELOPMENT.md`.

`scripts/check_readme.sh` checks step 2 in CI. Without it nothing is published.

## README style

Clean and short. The big picture first, details in `docs/`. Short sentences, short lists, no blocks of text.
Only describe what works on `main`.

## Rules

- Logic goes in `UmbraKit` or `RecipeKit` with a test. Screens only draw.
- A day runs from night to night (`DayWindow`, `DayTurn`). "Today" is `model.today`, never the date of `Date()`.
- Never commit health data, exports, logs or backups: the repo is public.
- Code copied from others needs a license that allows it and a line in `docs/ACKNOWLEDGEMENTS.md`.
