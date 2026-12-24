"""Prints what the UI tests did: failures with their reason first, then the slowest tests.
Usage: python3 scripts/test_report.py <file.xcresult> [ui.log]   (also written to the GitHub run page)
Leaves with an error when a test failed or when nothing ran, so a broken run can never look green."""
import json, os, re, subprocess, sys

raw = subprocess.run(["xcrun", "xcresulttool", "get", "test-results", "tests", "--path", sys.argv[1], "--compact"],
                     capture_output=True, text=True, check=True).stdout
tests = []


def messages(node):
    found = [node["name"]] if node.get("nodeType") == "Failure Message" else []
    for child in node.get("children", []):
        found += messages(child)
    return found


def walk(node):
    if node.get("nodeType") == "Test Case":
        tests.append((node["name"], node.get("result", "?"), node.get("durationInSeconds") or 0, messages(node)))
        return
    for child in node.get("children", []):
        walk(child)


for top in json.loads(raw).get("testNodes", []):
    walk(top)

failed = [t for t in tests if t[1] not in ("Passed", "Skipped", "Expected Failure")]
shaky = [t for t in tests if t[1] == "Passed" and t[3]]
lines = [f"## UI tests: {len(tests) - len(failed)} of {len(tests)} passed", ""]
for name, result, _, why in failed:
    lines.append(f"- ❌ **{name}** ({result})")
    lines += [f"  - {reason}" for reason in why]
for name, _, _, why in shaky:
    lines.append(f"- ⚠️ **{name}** passed only on the second try: {why[0]}")
lines += ["", "| Test | Seconds |", "|---|---|"]
lines += [f"| {name} | {seconds:.0f} |" for name, _, seconds, _ in sorted(tests, key=lambda t: -t[2])]


def slow_steps(log):
    """The single steps that took longest, from the "t = 12.34s Tap ..." lines: where to look when it gets slow."""
    steps, before, total = [], None, {}
    for line in open(log, errors="replace"):
        match = re.match(r"\s+t =\s+([\d.]+)s (\s*)(.*)", line)
        if not match:
            continue
        now, what = float(match[1]), match[3].strip()
        if before and now >= before[0]:
            steps.append((now - before[0], before[1]))
            kind = " ".join(before[1].split()[:2])
            total[kind] = total.get(kind, 0) + now - before[0]
        before = (now, what)
    out = ["", "<details><summary>Slowest steps</summary>", ""]
    out += [f"- {seconds:.1f} s: {what[:140]}" for seconds, what in sorted(steps, reverse=True)[:15]]
    out += ["", "Time per kind of step:"]
    out += [f"- {seconds:.0f} s: {kind}" for kind, seconds in sorted(total.items(), key=lambda k: -k[1])[:12]]
    return out + ["", "</details>"]


if len(sys.argv) > 2:
    lines += slow_steps(sys.argv[2])
text = "\n".join(lines)
print(text)
# Also as notes on the run, so the reason shows without opening the log.
for name, _, _, why in failed:
    print(f"::error title={name}::" + " / ".join(why)[:900].replace("\n", " "))
if os.environ.get("GITHUB_STEP_SUMMARY"):
    with open(os.environ["GITHUB_STEP_SUMMARY"], "a") as f:
        f.write(text + "\n")
sys.exit(1 if failed or not tests else 0)
