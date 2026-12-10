"""Check the real upstream checkout and toolchain before an expensive full build."""
import json
import pathlib
import subprocess
import sys

root = pathlib.Path(__file__).resolve().parents[2]
lock = json.loads((root / "migration/telegram-ios/upstream.lock.json").read_text())
source = root / lock["source_path"]
output = root / "migration/telegram-ios/report.json"
report = {"repository": lock["repository"], "expected_commit": lock["commit"],
          "stage": "ghostgram-feature-integration", "ipa_built": False, "blockers": []}
if not source.is_dir():
    report["blockers"].append("Ghostgram source checkout is missing.")
else:
    report["actual_commit"] = subprocess.check_output(
        ["git", "-C", str(source), "rev-parse", "HEAD"], text=True).strip()
    if report["actual_commit"] != lock["commit"]:
        report["blockers"].append("Upstream SHA does not match the reviewed pin.")
    versions = json.loads((source / "versions.json").read_text())
    report["upstream_versions"] = versions
    required = ["Telegram", "submodules/TelegramCore", "submodules/TelegramUI",
                "submodules/Postbox", "submodules/TgVoipWebrtc", "submodules/TelegramCallsUI",
                "Ghostgram/GGCore", "Ghostgram/GGHooks", "Ghostgram/GGSettingsUI",
                "Ghostgram/Features/AntiDelete", "Ghostgram/Features/GhostMode"]
    report["source_components"] = {p: (source / p).is_dir() for p in required}
    if not all(report["source_components"].values()):
        report["blockers"].append("Expected official source components are missing.")
    report["submodules"] = subprocess.check_output(
        ["git", "-C", str(source), "submodule", "status"], text=True).splitlines()
    report["recursive_dependencies_ready"] = all(
        not line.startswith(("-", "+", "U")) for line in report["submodules"])
    if not report["recursive_dependencies_ready"]:
        report["dependency_checkout_required"] = True
    report["license_files"] = [str(p.relative_to(source)) for p in source.rglob("*")
        if p.is_file() and p.name.lower() in ("license", "license.txt", "license.md", "copying")]
    installed = []
    for app in sorted(pathlib.Path("/Applications").glob("Xcode*.app")):
        executable = app / "Contents/Developer/usr/bin/xcodebuild"
        if executable.exists():
            result = subprocess.run([str(executable), "-version"], text=True, capture_output=True)
            installed.append({"path": str(app), "version": result.stdout.strip()})
    report["installed_xcodes"] = installed
    expected = "Xcode " + versions["xcode"]
    matches = [x for x in installed if x["version"].splitlines()[:1] == [expected]]
    if not matches:
        report["blockers"].append("Required " + expected + " is not installed on the standard runner.")
    else:
        report["developer_dir"] = matches[0]["path"] + "/Contents/Developer"
report["remaining_release_gates"] = [
    "Build unsigned candidate using upstream Bazel pipeline; do not use legacy XcodeGen.",
    "Apply GHOSTGRAM name/icon/configuration, retain upstream license notices and publish changes.",
    "Audit native dependencies and complete source/license inventory before distribution.",
    "Validate signing/app groups/keychain/notification and CallKit entitlements.",
    "Keep candidate separate from installed TDLib app until storage migration is verified.",
    "Verify authorization, chats, profiles, privacy and calls on physical iPhone."]
output.write_text(json.dumps(report, indent=2) + "
                ")
print(json.dumps(report, indent=2))
sys.exit(1 if report["blockers"] else 0)
