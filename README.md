<p align="center">
  <img src="design/app-icon-preview.png" alt="Umbra logo" width="120"><br>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="design/wordmark.png">
    <img src="design/wordmark-dark.png" alt="umbra" width="260">
  </picture>
</p>

<p align="center">
  <b>Your health, on your phone, and nowhere else.</b><br>
  An iPhone app for the WHOOP 5.0 band. No subscription, no account.
</p>

<!-- tutorial:start (at the release the video takes the place of these pictures, see tutorial/) -->
<p align="center">
  <img src="https://raw.githubusercontent.com/Snowyxa/Umbra/ci-screenshots/01-home-top.png" alt="Home" width="24%">
  <img src="https://raw.githubusercontent.com/Snowyxa/Umbra/ci-screenshots/09-health.png" alt="Health" width="24%">
  <img src="https://raw.githubusercontent.com/Snowyxa/Umbra/ci-screenshots/16-training-top.png" alt="Training" width="24%">
  <img src="https://raw.githubusercontent.com/Snowyxa/Umbra/ci-screenshots/12-kitchen.png" alt="Kitchen" width="24%">
</p>
<p align="center"><sub>Demo data. These pictures come from the latest test run, so they can be slightly ahead of the released version.</sub></p>
<!-- tutorial:end -->

## How it works

1. The **band** measures your heartbeat and movement.
2. **Umbra** reads that over Bluetooth and works out your sleep, recovery and strain.
3. You see **how ready you are today**, and what to do with it.

<!-- Keep this list in step with WHATS_NEW.md. scripts/check_readme.sh checks the line below. -->
<!-- covers: Themes, injuries and a smarter day change -->
## What's in it

| | |
|---|---|
| **Home** | Sleep, recovery and strain in three rings. Your day runs from night to night, not from midnight. |
| **Health** | Live heart rate, stress, HRV, breathing, VO₂ max, weight and Umbra Age. |
| **Training** | A week plan and gym workouts that adapt to your recovery and injuries, plus guided stretching with the Bend-O-Meter. |
| **Kitchen** | Save recipes from Instagram, TikTok and YouTube, and make a shopping list. You can switch it off. |
| **Coach** | An AI that knows your numbers and runs on the phone itself. |
| **Alarm** | The band wakes you by vibrating. Your phone rings 2 minutes later as a backup. |
| **Themes** | Five looks, or make your own. |

Umbra also learns your habits: when you sleep, and which sport you're doing.

## Install

You need an iPhone, a WHOOP 5.0 band and [SideStore](https://sidestore.io).

1. In SideStore, open **Sources** and tap **+**.
2. Paste this address:
   ```
   https://github.com/Snowyxa/Umbra/releases/download/latest/altstore-source.json
   ```
3. Open the Umbra source and tap **Get**.

New versions show up in SideStore under **My Apps**.

**Good to know**

- Don't use the WHOOP app at the same time. Whichever app reads the band's memory first gets the data.
- The band must run firmware that shares its memory (tested: 50.41.1.0). On newer, locked firmware you only get
  data while the phone is connected.

## Your data

- Your health data is stored on your phone. Umbra has no server and no account.
- Backups are made automatically. Find them in the **Files** app, under Umbra.
- You can export everything, any time.

## Not there yet

Umbra is in **beta**, so numbers can still change. Blood oxygen isn't measured yet.

## Read more

- [How the numbers are made](docs/HOW_IT_WORKS.md): formulas, sources, syncing and storage
- [Building and changing Umbra](docs/DEVELOPMENT.md): code layout, tests, releases and security
- [What's new](WHATS_NEW.md)

## License

The **code** is free to use, change and share under the [MIT license](LICENSE). Keep the copyright notice in.

The **Umbra name, logo and artwork** are not included. Make your own version, but give it
[its own name and look](BRANDING.md).

Built with the help of [other people's open work](ACKNOWLEDGEMENTS.md).

---

<sub>A personal project. Not made by, connected to or approved by WHOOP. Not medical advice.</sub>
