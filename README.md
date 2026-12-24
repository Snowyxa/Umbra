<p align="center">
  <img src="design/app-icon-preview.png" alt="Umbra logo" width="110"><br>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="design/wordmark.png">
    <img src="design/wordmark-dark.png" alt="umbra" width="240">
  </picture>
</p>

<p align="center">
  <b>Your WHOOP 5.0 band, without the subscription.</b><br>
  An iPhone app that keeps your health data on your phone.
</p>

<p align="center">
  <img src="docs/images/home.png" alt="Home" width="30%">
  <img src="docs/images/sleep.png" alt="Sleep" width="30%">
  <img src="docs/images/health.png" alt="Health" width="30%">
</p>
<p align="center">
  <img src="docs/images/training.png" alt="Training" width="30%">
  <img src="docs/images/coach.png" alt="Coach" width="30%">
  <img src="docs/images/kitchen.png" alt="Kitchen" width="30%">
</p>

<!-- scripts/check_readme.sh checks the line below. -->
<!-- covers: The cat can fly -->
## What it does

- **Home:** your sleep, recovery and strain
- **Health:** heart rate, stress, HRV and more
- **Training:** workouts and stretching that fit your day
- **Coach:** an AI on your phone that knows your numbers
- **Kitchen:** your saved recipes
- **Alarm:** your band wakes you by vibrating

## A quick look

<p align="center">
  <a href="https://github.com/Snowyxa/Umbra/blob/tutorial-media/tutorial.mp4"><img src="https://raw.githubusercontent.com/Snowyxa/Umbra/tutorial-media/tutorial.gif" alt="A short walk through Umbra" width="800"></a>
</p>
<p align="center"><a href="https://github.com/Snowyxa/Umbra/blob/tutorial-media/tutorial.mp4"><b>▶ Play the video</b></a> · demo data, no sound</p>

## Install

You need an iPhone (iOS 17 or newer), a WHOOP 5.0 band and [SideStore](https://sidestore.io).

1. In SideStore, open **Sources** and tap **+**.
2. Paste this address:
   ```
   https://github.com/Snowyxa/Umbra/releases/download/latest/altstore-source.json
   ```
3. Open Umbra and tap **Get**.

**Before you start**

- Don't use the WHOOP app at the same time.
- Umbra is a **beta**. It's tested with band firmware 50.41.1.0. Newer firmware may only send data while your phone is near.

## Your data

No account and no Umbra server. Umbra only goes online to download the Coach, read a recipe link, or let the Coach look
something up (you can switch that off). Speech goes to Apple if your iPhone can't turn it into text itself.

## More

[How the numbers are made](docs/HOW_IT_WORKS.md) · [What's new](WHATS_NEW.md) · [For developers](docs/DEVELOPMENT.md) · [Thanks to](docs/ACKNOWLEDGEMENTS.md)

The code is [MIT](LICENSE). The name, logo and artwork [are not](docs/BRANDING.md).

<sub>A personal project. Not made by, connected to or approved by WHOOP. Not medical advice.</sub>
