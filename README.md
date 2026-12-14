<p align="center"><img src="design/app-icon-preview.png" alt="Umbra logo" width="140"><br><img src="design/wordmark.png" alt="Umbra" width="360"></p>

# Umbra

An iPhone app for the WHOOP 5.0 band. Private, on your phone, no subscription.

> Personal project. Not made by WHOOP. Not medical advice.

## Install

1. Push to `main`. GitHub builds the app (about 10 minutes).
2. On your iPhone open **Releases → latest** in this repo.
3. Download **Umbra.ipa** and open it with **AltStore**.

## What's where

- `UmbraKit/`: all the logic (band messages, formulas). Every file is tested.
- `Umbra/`: the screens and the Bluetooth connection.
- `design/`: logo, band drawing and the Python check of every formula.

## Progress

- ✅ **1. Basics:** Home, Profile, Device settings, live heart rate, battery, logo
- ⬜ **2. Saving data:** database, recording in the background, pulling history off the band
- ⬜ **3. Sleep and recovery:** real sleep, HRV, resting heart rate, recovery, alarm
- ⬜ **4. Effort:** strain, heart rate zones, calories, auto-detected workouts, stress, steps
- ⬜ **5. Health:** Health tab, VO₂ max, Umbra Age, journal, coach

Until step 2 is done, Home shows **demo data**. Turn it off in Profile.
