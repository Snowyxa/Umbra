<p align="center"><img src="design/app-icon-preview.png" alt="Umbra logo" width="160"><br><img src="design/wordmark.png" alt="Umbra" width="420"></p>

# Umbra

Your own iPhone app for the WHOOP 5.0 band. Local, private, no subscription.
All the maths runs on your phone.

> Personal project. Not made by or connected to WHOOP. Not medical advice.

## Install on your iPhone (no Mac needed)

1. Push to `main`. GitHub builds the app by itself (about 10 minutes).
2. On your iPhone, open the **Releases** page of this repo → **latest**.
3. Download **Umbra.ipa** and open it with **AltStore**.

## How the code is organised

| Folder | What is in it | Tested? |
| --- | --- | --- |
| `UmbraKit/` | Everything with logic: Bluetooth messages, formulas, screen text | Yes, every file |
| `Umbra/` | The iPhone app: screens, Bluetooth connection, settings | Built on every push |
| `design/` | Logo generator and the Python versions of every formula | — |

The rule: **if it can be wrong, it lives in UmbraKit and has a test.**
Screens only draw what UmbraKit tells them.

## Tests

- Run them: `swift test --package-path UmbraKit`
- GitHub runs them on every push, on macOS and on Linux.
- Expected numbers come from a separate Python version (`design/test_vectors.py`),
  so each formula is checked by two different implementations.

## Iterations

| # | What | Status |
| --- | --- | --- |
| 1 | Core library + tests, logo, Home dashboard, live heart rate, battery | ✅ this one |
| 2 | Database, background recording, history sync from the band | next |
| 3 | Real sleep, HRV, resting HR, recovery; band alarm modes | |
| 4 | Strain, zones, calories, auto activities, stress, steps | |
| 5 | Health tab, VO₂ max, Umbra Age, journal, AI coach | |

Until iteration 2 stores real days, the dashboard shows **demo data** (marked on screen).
Turn it off in Profile.

## Open the project on a Mac (optional)

```sh
brew install xcodegen
xcodegen generate
open Umbra.xcodeproj
```

See `ACKNOWLEDGEMENTS.md` for the open-source work this builds on.
