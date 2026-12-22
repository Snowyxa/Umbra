"""Writes altstore-source.json: the list SideStore reads to offer Umbra updates.
Usage: python3 scripts/altstore_source.py <version> <build> <ipa path> <out path> [previous source.json]
With the previous file, the last versions stay in the list, so SideStore can also go back to one."""
import datetime, hashlib, json, os, sys

version, build, ipa, out = sys.argv[1:5]
previous = sys.argv[5] if len(sys.argv) > 5 else None
KEEP = 5
repo = "Snowyxa/Umbra"
releases = f"https://github.com/{repo}/releases/download"
# SideStore caches pictures by address, so a new commit gets a new address and the new logo shows.
icon = f"https://raw.githubusercontent.com/{repo}/main/design/app-icon-preview.png?v={os.environ.get('GITHUB_SHA', build)[:7]}"

with open(ipa, "rb") as f:
    checksum = hashlib.sha256(f.read()).hexdigest()

versions = [{
    "version": version,
    "buildVersion": build,
    "date": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    "localizedDescription": f"Build {build}",
    "downloadURL": f"{releases}/v{version}/Umbra.ipa",
    "size": os.path.getsize(ipa),
    "sha256": checksum,
    "minOSVersion": "17.0",
}]
if previous and os.path.exists(previous):
    try:
        with open(previous) as f:
            old = json.load(f)["apps"][0]["versions"]
        # Older entries all pointed at the same "latest" file; only ones with their own file can be kept.
        versions += [v for v in old if v["version"] != version and f"{releases}/v" in v["downloadURL"]]
    except (ValueError, KeyError, IndexError):
        print("previous source not readable, starting a new list")
versions = versions[:KEEP]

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
        "versions": versions,
        "appPermissions": {
            "entitlements": ["com.apple.security.application-groups"],
            "privacy": {
                "NSBluetoothAlwaysUsageDescription": "Umbra connects to your WHOOP band.",
                "NSLocationWhenInUseUsageDescription": "Umbra uses your location for sunset times in the sleep planner.",
                "NSMicrophoneUsageDescription": "Umbra listens while you talk to the Companion.",
                "NSMotionUsageDescription": "Umbra counts your steps with the iPhone.",
                "NSSpeechRecognitionUsageDescription": "Umbra turns what you say to the Companion into text.",
            },
        },
    }],
    "news": [],
}
with open(out, "w") as f:
    json.dump(source, f, indent=2)
print(f"{out}: Umbra {version} ({build}), {len(versions)} version(s), sha256 {checksum}")
