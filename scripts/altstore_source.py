"""Writes altstore-source.json: the list AltStore reads to offer Umbra updates.
Usage: python3 scripts/altstore_source.py <version> <build> <ipa path> <out path>"""
import json, os, sys, datetime

version, build, ipa, out = sys.argv[1:5]
repo = "Snowyxa/Umbra"
# SideStore caches pictures by address, so a new commit gets a new address and the new logo shows.
icon = f"https://raw.githubusercontent.com/{repo}/main/design/app-icon-preview.png?v={os.environ.get('GITHUB_SHA', build)[:7]}"
source = {
    "name": "Umbra",
    "identifier": "app.umbra.source",
    "subtitle": "Your WHOOP band, on your phone.",
    "website": f"https://github.com/{repo}",
    "iconURL": icon,
    "apps": [{
        "name": "Umbra",
        "bundleIdentifier": "app.umbra.personal",
        "developerName": "Snowyxa",
        "subtitle": "Sleep, strain and recovery from your WHOOP 5.0.",
        "localizedDescription": "Umbra reads your WHOOP 5.0 band over Bluetooth and keeps everything on your phone.",
        "iconURL": icon,
        "tintColor": "7FE0FF",
        "category": "lifestyle",
        "versions": [{
            "version": version,
            "buildVersion": build,
            "date": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
            "localizedDescription": f"Build {build}",
            "downloadURL": f"https://github.com/{repo}/releases/download/latest/Umbra.ipa",
            "size": os.path.getsize(ipa),
            "minOSVersion": "17.0",
        }],
        "appPermissions": {
            "entitlements": ["com.apple.security.application-groups"],
            "privacy": {
                "NSBluetoothAlwaysUsageDescription": "Umbra connects to your WHOOP band.",
                "NSLocationWhenInUseUsageDescription": "Umbra uses your location for sunset times in the sleep planner.",
                "NSMicrophoneUsageDescription": "Umbra listens while you talk to the Companion.",
                "NSSpeechRecognitionUsageDescription": "Umbra turns what you say to the Companion into text.",
            },
        },
    }],
    "news": [],
}
with open(out, "w") as f:
    json.dump(source, f, indent=2)
print(f"{out}: Umbra {version} ({build})")
