<p align="center">
  <img src="design/app-icon-preview.png" alt="Umbra logo" width="140"><br>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="design/wordmark.png">
    <img src="design/wordmark-dark.png" alt="umbra" width="300">
  </picture>
</p>

# Umbra

An iPhone app for the WHOOP 5.0 band. Private, on your phone, no subscription.

> Personal project. Not made by WHOOP. Not medical advice.

## Install (once)

1. In **SideStore** on your iPhone, open **Sources** → **+**.
2. Paste: `https://github.com/Snowyxa/Umbra/releases/download/latest/altstore-source.json`
3. Open the Umbra source and tap **Get**.

## Update

Push to `main`. About 15 minutes later SideStore shows **Update** next to Umbra
(**My Apps**, pull down to refresh).

## What's where

- `UmbraKit/`: all the logic (band messages, formulas). Every file is tested.
- `Umbra/`: the screens and the Bluetooth connection.
- `RecipeKit/`: the Kitchen logic (reading captions, ingredients, scaling, unit convert). Tested too.
- `UmbraShare/`: the Share extension. It uses one more app slot (3 with SideStore and Umbra).
- `design/`: logo, band drawing and the Python check of every formula.

## Tests on GitHub

- **Every push:** the logic tests run and a new Umbra.ipa is built (about 15 minutes).
- **Every night (04:17 Belgian time):** the screen tests also run (about 35 minutes).
- **Run them now:** GitHub → Actions → CI → Run workflow. Or put `[ui]` in a commit message.

## Progress

- ✅ **1. Basics:** Home, Profile, Device settings, Sleep Planner, live heart rate, battery, logo
- ✅ **2. Saving data:** every heart-rate reading saved on the phone, recorded in the background
- ✅ **3. Auto-detection:** sleep, naps and workouts found from heart rate; add, edit or delete them
- ✅ **4. Coach:** chat or talk with Umbra AI, a free open model (Qwen 3) downloaded once and run on the iPhone
- ✅ **Kitchen:** save recipes from Instagram, TikTok, YouTube or any recipe site (Share → Umbra), and log what you ate. Switch it off in Profile.
- ⬜ **5. Band history:** pulling stored data off the band (needs older firmware)
- ⬜ **6. Sensors:** blood oxygen, skin temperature, breathing rate (needs older firmware)

**Something wrong?** Profile → Troubleshooting → Export error log, and send the file.

Home shows your own data for days Umbra recorded. **Demo data** fills the other days; turn it off in Profile.
