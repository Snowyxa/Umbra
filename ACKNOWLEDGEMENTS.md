# Acknowledgements

Umbra's Bluetooth code is written from scratch, using these public references:

- **WhoopBLE** by Asher Cohen — MIT License — https://github.com/Asherlc/whoop-ble-swift
  Battery event layout, alarm command layout, realtime packet offsets,
  history download steps (range, request, chunk metadata, ack layout).
- **Dofek WHOOP BLE protocol notes** — https://github.com/Asherlc/dofek/blob/main/docs/whoop-ble-protocol.md
  UUIDs, frame layout, checksums, command and packet numbers, a captured test frame.
- **OpenWhoop**, **OpenStrap**, **NOOP** and the **reverse-engineering-whoop-post** guide
  for ideas on formulas and app structure (no code copied).
- **OpenStrap** (AGPL) — https://github.com/OpenStrap/edge and .../protocol —
  for the WHOOP 5 firmware-update flow (`UmbraKit/.../FirmwareFlash.swift`): the four
  steps (start 0x8E, load-block 0x8F, verify 0x53, install 0x90), 128-byte blocks and the
  verify-before-install / battery / commit-unknown guards. Reimplemented in Swift from the
  protocol; no OpenStrap (Dart/AGPL) code is copied. Umbra never ships, downloads or modifies
  firmware — the user supplies the image and the band's own bootloader validates it.

Formulas: Banister TRIMP, Malik RR filtering, RMSSD, Tanaka max heart rate,
Keytel and Mifflin-St Jeor calories, Uth VO₂ max, NOAA solar equations.

Logo typeface: Cinzel by Natanael Gama (SIL Open Font License).

WhoopBLE MIT notice:

    Copyright (c) 2025-2026 Asher Cohen
    Permission is hereby granted, free of charge, to any person obtaining a copy
    of this software and associated documentation files (the "Software"), to deal
    in the Software without restriction, including without limitation the rights
    to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
    copies of the Software, and to permit persons to whom the Software is
    furnished to do so, subject to the following conditions:
    The above copyright notice and this permission notice shall be included in all
    copies or substantial portions of the Software.
    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND.

## Comfortaa

Typeface by Johan Aakerlund and the Comfortaa Project Authors, SIL Open Font License 1.1
(`Umbra/Resources/Fonts/Comfortaa-OFL.txt`). Used for the umbra name on the startup screen and Profile.

## Montserrat

Typeface by Julieta Ulanovsky and the Montserrat Project Authors, SIL Open Font License 1.1
(`Umbra/Resources/Fonts/Montserrat-OFL.txt`). Used as a free stand-in for the look of WHOOP's app type.
