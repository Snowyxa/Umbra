# Acknowledgements

Umbra's Bluetooth code is written from scratch, using these public references:

- **WhoopBLE** by Asher Cohen — MIT License — https://github.com/Asherlc/whoop-ble-swift
  Battery event layout, alarm command layout, realtime packet offsets,
  history download steps (range, request, chunk metadata, ack layout).
- **Dofek WHOOP BLE protocol notes** — https://github.com/Asherlc/dofek/blob/main/docs/whoop-ble-protocol.md
  UUIDs, frame layout, checksums, command and packet numbers, a captured test frame.
- **OpenWhoop**, **OpenStrap**, **NOOP** and the **reverse-engineering-whoop-post** guide
  for ideas on formulas and app structure (no code copied). OpenStrap and NOOP also confirmed on real bands
  how the clock is read and set (`BandClock.swift`, written from scratch). NOOP's protocol notes also describe the
  band's broadcast setting (`BroadcastCheck.swift`, written from scratch; NOOP's own license is noncommercial).
  Where the step counter, the walking label and blood oxygen are in a record, and how sure that is, comes from the notes and
  measurements of NOOP's and OpenStrap's contributors (`BandExtras.swift`, written from scratch).
- **OpenStrap** (AGPL) — https://github.com/OpenStrap/edge and .../protocol —
  for the WHOOP 5 firmware-update flow (`UmbraKit/.../FirmwareFlash.swift`): the four
  steps (start 0x8E, load-block 0x8F, verify 0x53, install 0x90), 128-byte blocks and the
  verify-before-install / battery / commit-unknown guards. Reimplemented in Swift from the
  protocol; no OpenStrap (Dart/AGPL) code is copied. Umbra never ships, downloads or modifies
  firmware — the user supplies the image and the band's own bootloader validates it.
- **WHOOP's list of activities** — https://support.whoop.com/s/article/List-of-WHOOP-Activities — names only
  (`ActivityKind.swift`), read from the list in **totem** by Brian Gao (MIT License, https://github.com/thebriangao/totem).
  The groups, symbols and effort values are Umbra's own.

Formulas: Banister TRIMP, Malik RR filtering, RMSSD, Tanaka max heart rate,
Keytel and Mifflin-St Jeor calories, Uth VO₂ max, NOAA solar equations.

## Exercise pictures

In `Umbra/Resources/Moves`, made by `scripts/make_pictures.py`.

- **Drawings** (`move-*.png`): from [Everkinetic](https://github.com/everkinetic/data) by Greg Priday,
  [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). Changed: made white on transparent, resized and
  put both poses on one square. These changed pictures are shared under CC BY-SA 4.0 too, not under Umbra's MIT license.
- **Muscle map** (`body-*.png`): drawn from the shapes in
  [react-native-body-highlighter](https://github.com/HichamELBSI/react-native-body-highlighter)
  by ELABBASSI Hicham, MIT License.

## The Coach's AI

- **Models:** MiniCPM5 2B by OpenBMB, and Qwen3 1.7B and 4B by the Qwen team (all Apache License 2.0), in the 4-bit versions of mlx-community.
  Not part of the app: Umbra downloads the one you pick from Hugging Face.
- **Umbra's Coach training** for MiniCPM5 2B: a small add-on (LoRA, Apache License 2.0) trained on made-up chats only.
  It sits on top of OpenBMB's model, which is not changed.
- **Engine:** [mlx-swift](https://github.com/ml-explore/mlx-swift) and
  [mlx-swift-lm](https://github.com/ml-explore/mlx-swift-lm) by Apple's MLX team (MIT License).
- **Around it:** [swift-transformers](https://github.com/huggingface/swift-transformers),
  [swift-huggingface](https://github.com/huggingface/swift-huggingface) and
  [swift-jinja](https://github.com/huggingface/swift-jinja) by Hugging Face, and Apple's swift-collections, swift-crypto,
  swift-asn1, swift-numerics and swift-syntax (Apache License 2.0). [EventSource](https://github.com/mattt/EventSource) and
  [yyjson](https://github.com/ibireme/yyjson) (MIT License).

The exact versions are in `Package.resolved`. The full license texts, WhoopBLE's included, come with the app:
`Umbra/Resources/Licenses.txt`.

## Comfortaa

Typeface by Johan Aakerlund and the Comfortaa Project Authors, SIL Open Font License 1.1
(`Umbra/Resources/Fonts/Comfortaa-OFL.txt`). Used for the umbra name on the startup screen and Profile.

## Montserrat

Typeface by Julieta Ulanovsky and the Montserrat Project Authors, SIL Open Font License 1.1
(`Umbra/Resources/Fonts/Montserrat-OFL.txt`). Used as a free stand-in for the look of WHOOP's app type.
