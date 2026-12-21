<p align="center">
  <img src="design/app-icon-preview.png" alt="Umbra logo" width="140"><br>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="design/wordmark.png">
    <img src="design/wordmark-dark.png" alt="umbra" width="300">
  </picture>
</p>

# Umbra

An iPhone app for the WHOOP 5.0 band. Private, on your phone, no subscription.

## Install (once)

1. In **SideStore** on your iPhone, open **Sources** → **+**.
2. Paste: `https://github.com/Snowyxa/Umbra/releases/download/latest/altstore-source.json`
3. Open the Umbra source and tap **Get**.

Needs band firmware that hands over its memory (tested target: 50.41.1.0). On newer, locked
firmware Umbra still works, but only on live heart rate while the phone is connected.
Don't run the WHOOP app at the same time: whichever app downloads the band's memory first gets it.

## Update

Push to `main`. About 15 minutes later SideStore shows **Update** next to Umbra
(**My Apps**, pull down to refresh).

## What it measures

| | How | Source |
|---|---|---|
| Heart rate, beat gaps | Live stream + the band's memory | WHOOP BLE protocol (WhoopBLE, MIT) |
| HRV | RMSSD in sleep, Malik filter, ln + 7-night blend | Task Force 1996; Plews et al. |
| Resting HR | Lowest 5-minute average in sleep | |
| Breathing rate | From beat gaps (respiratory sinus arrhythmia) | Lomb–Scargle |
| Recovery | HRV, resting HR, sleep vs your 30-night normal | |
| Strain 0–21 | Banister TRIMP, log scale | Banister 1991 |
| Sleep + stages | Heart rate and HRV through the night | |
| Calories | Cunningham / ten Haaf rest, Keytel / Swain active | |
| VO₂ max | 15.3 × max HR ÷ resting HR | Uth 2004 |
| Umbra Age | Sleep, regularity, VO₂ max, zones, steps, strength → years | Yin 2017, Windred 2024, Kodama 2009, Arem 2015, Banach 2023, Momma 2022 |

**Not yet as good as WHOOP:** sleep uses heart rate only (no motion yet), and blood oxygen and
skin temperature aren't decoded for the 5.0 yet. Their bytes are already being saved (see below).

## Your data

- Everything is on the phone. Nothing is uploaded.
- **Raw band data:** every byte the band sends is kept, one file per day, in the Files app
  (On My iPhone → Umbra → Raw band data). After an update that decodes more, Profile → Data and help →
  **Re-read band data** fills in your old days.
- **Day file:** Profile → Data and help → Share yesterday. One small file with the day per minute, to
  check and tune the numbers.
- **Backups:** Keychain lifeboat (survives reinstall) and optional full backups to a Files folder.

## Alarm

The band vibrates at your alarm time (set in the Sleep Planner, programmed again on every connection).
The phone rings 2 minutes later as a backup. Pick the strength and feel it in Band settings →
Advanced → **Alarm vibration**.

## Syncing

- Leave Umbra in the background: the band streams all the time, and its memory is checked on every
  connection and every 30 minutes.
- **Green** = everything is in. **Orange** = more than 5 minutes still has to come in. **Red** = no band.
- "Last sync" is the moment up to which your data is really on the phone.
- Swiping Umbra away stops syncing (iOS doesn't restart it). Umbra tells you once when that happens.

## Notifications

Umbra closed, band battery (20% and 10%), recovery ready, unusual night, and bedtime (off by default).
Switch them in Profile → Notifications.

## Kitchen from the Share sheet

Share → Umbra only drops the link and closes. Umbra reads the recipe when you open it. A link that
fails stays on the Kitchen page with the reason and a Retry button.

## What's where

- `UmbraKit/`: all the logic (band messages, formulas, raw archive). Every file is tested.
- `Umbra/`: the screens, Bluetooth and storage.
- `RecipeKit/`: the Kitchen logic. Tested too.
- `UmbraShare/`: the Share extension (one more app slot).
- `design/`: logo, band drawing and the Python check of every formula.

## Tests on GitHub

- **Every push:** logic tests + a new Umbra.ipa (about 15 minutes).
- **Every night (04:17 Belgian time):** the screen tests too (about 35 minutes).
- **Run them now:** GitHub → Actions → CI → Run workflow, or put `[ui]` in a commit message.

**Something wrong?** Profile → Troubleshooting → Export error log, and send the file.

> Personal project. Not made by WHOOP. Not medical advice.
