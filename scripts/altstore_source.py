"""Writes altstore-source.json: the list SideStore reads to offer Umbra updates.
Usage: python3 scripts/altstore_source.py <version> <build> <ipa path> <out path> [previous source.json]
With the previous file, the last versions stay in the list, so SideStore can also go back to one.
The text people see with the update is the newest part of WHATS_NEW.md; it's also written to notes.md for the GitHub release."""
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

def newest_notes(path="WHATS_NEW.md"):
    """Title and text of the first '## ' part."""
    with open(path, encoding="utf-8") as f:
        parts = f.read().split("\n## ")
    if len(parts) < 2:
        sys.exit(f"{path} has no '## ' part")
    title, _, text = parts[1].partition("\n")
    return title.strip(), text.strip()


old = []
if previous and os.path.exists(previous):
    try:
        with open(previous, encoding="utf-8") as f:
            # Older entries all pointed at the same "latest" file; only ones with their own file can be kept.
            old = [v for v in json.load(f)["apps"][0]["versions"] if v["version"] != version and f"{releases}/v" in v["downloadURL"]]
    except (ValueError, KeyError, IndexError):
        print("previous source not readable, starting a new list")

title, text = newest_notes()
notes = f"{title}\n\n{text}"
if any(notes in v["localizedDescription"] for v in old):
    notes = f"Maintenance update. Nothing changes in how Umbra looks or works.\n\nLATEST CHANGES\n{notes}"
with open("notes.md", "w", encoding="utf-8") as f:
    f.write(notes + "\n")

versions = [{
    "version": version,
    "buildVersion": build,
    "date": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    "localizedDescription": notes,
    "downloadURL": f"{releases}/v{version}/Umbra.ipa",
    "size": os.path.getsize(ipa),
    "sha256": checksum,
    "minOSVersion": "17.0",
}]
versions = (versions + old)[:KEEP]

source = {
    "name": "Umbra",
    "identifier": "app.umbra.source",
    "subtitle": "Beta. Your WHOOP band, on your phone.",
    "website": f"https://github.com/{repo}",
    "iconURL": icon,
    "apps": [{
        "name": "Umbra",
        "bundleIdentifier": "app.umbra.personal",
        "developerName": "Snowyxa",
        "subtitle": "Beta. Sleep, strain and recovery from your WHOOP 5.0.",
        "localizedDescription": "Umbra reads your WHOOP 5.0 band over Bluetooth and keeps everything on your phone.\n\nThis is a beta: numbers can still change, and things can break. Version 1.0 will be the first full release.",
        "iconURL": icon,
        "tintColor": "7FE0FF",
        "category": "lifestyle",
        "versions": versions,
        "appPermissions": {
            "entitlements": ["com.apple.security.application-groups"],
            "privacy": {
                "NSBluetoothAlwaysUsageDescription": "Umbra connects to your WHOOP band.",
                "NSLocationWhenInUseUsageDescription": "Umbra uses your location for sunset times in the sleep planner.",
                "NSMicrophoneUsageDescription": "Umbra records when you tap the microphone button, so you can talk to the Coach.",
                "NSMotionUsageDescription": "Umbra counts your steps with the iPhone.",
                "NSSpeechRecognitionUsageDescription": "Umbra turns what you say to the Coach into text.",
            },
        },
    }],
    "news": [],
}
with open(out, "w") as f:
    json.dump(source, f, indent=2)
print(f"{out}: Umbra {version} ({build}), {len(versions)} version(s), sha256 {checksum}")
