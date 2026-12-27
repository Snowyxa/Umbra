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
<!-- covers: A better Coach, and more from your band -->
## What it does

- **Home:** sleep, recovery and strain, with a dashboard you put together yourself
- **Health:** heart rate, stress, HRV and more
- **Training:** finds your workouts, knows which gym day is next and remembers your weights
- **Coach:** an AI on your phone that knows your numbers
- **Kitchen:** your saved recipes
- **Learns you:** your sleep need, your strain target and what your habits do to your recovery
- **Alarm:** your band wakes you by vibrating
- **Widget:** recovery, sleep and strain on your lock screen

## Light on your phone

- **AI:** only in memory while the Coach answers you
- **Bluetooth:** short, gentle downloads, and fewer while you listen to music
- **Battery and phone page:** shows how long your band lasts and what Umbra uses

## A quick look

<p align="center">
  <a href="docs/video.mp4"><img src="docs/video.gif" alt="A short walk through Umbra" width="760"></a>
</p>
<p align="center"><a href="docs/video.mp4"><b>▶ Play the video</b></a></p>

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

It stays on your iPhone: no account, no Umbra server. Umbra goes online for three things:

- downloading the Coach
- reading a recipe link
- letting the Coach look something up (you can switch that off)

Speech goes to Apple if your iPhone can't turn it into text itself. If you use iCloud Backup, that copy of your iPhone
includes Umbra.

## More

[How the numbers are made](docs/HOW_IT_WORKS.md) · [What's new](WHATS_NEW.md) · [For developers](docs/DEVELOPMENT.md) · [Thanks to](docs/ACKNOWLEDGEMENTS.md)

The code is [MIT](LICENSE). The name, logo and artwork [are not](docs/BRANDING.md).

<sub>A personal project. Not made by, connected to or approved by WHOOP. Not medical advice.</sub>
