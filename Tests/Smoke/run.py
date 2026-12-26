#!/usr/bin/env python3
"""Run application smoke tests in a staged Atlantis host and disposable profile."""

import argparse
import json
import os
import plistlib
import pwd
import re
import signal
import subprocess
import uuid
from pathlib import Path


EXCLUDED_TESTS = {
    "AtlantisNotificationsTests/testLiveWorldEventNotificationDeliveryAndClick": "uses macOS notification delivery",
}

# Tests of Atlantis launched without --profile-directory. They run only with
# --normal-launch, which isolates them with the staged bundle identifier and a
# disposable home folder.
NORMAL_LAUNCH_TESTS = {
    "AtlantisProfileTests/testDefaultPathsAndPreferencesWithoutFlag": "checks the default paths",
    "AtlantisPreferenceControllerTests/testResizedWindowKeepsItsFrameAcrossPaneSwitchesAndReopening":
        "uses saved window frames",
    "RDAtlantisSpawnTests/testBackgroundSpawnActivityUpdatesApplicationDockBadge": "uses the macOS Dock",
}

# Slow checks for one area. They run only when --test names the test or class
# itself, or with --include-opt-in.
OPT_IN_TESTS = {
    "ConnectionCharacterizationTests/testLiveCompressedSessionsSoak":
        "50 compressed sessions, about 30 seconds; run when changing MCCP",
    "WorldEventConditionTests":
        "every world event condition through the editor; run when changing conditions or the event editor",
    "WorldEventActionTests":
        "every world event action through the editor; run when changing actions or the event editor",
    "WorldEventEmptyFieldTests":
        "untouched and empty fields in each condition and action; run when changing their editors",
    "WorldEventEditorControlTests":
        "every control in the world event editor, stored and reloaded; run when changing its views",
}

# Tests of speech. macOS's speech code can crash or freeze the test host
# (#112, #118), and one of these plays audio. They run only when --test names
# the test itself, not its class, and not with --include-opt-in.
SPEECH_TESTS = {
    "ApplicationSmokeTests/testSpeakTextActionAndScriptBridgeSpeakAndInterrupt": "speaks aloud",
    "ApplicationSmokeTests/testSpeakTextEditorKeepsItsConfiguredText": "creates speech synthesizers",
    "WorldEventEmptyFieldTests/testNewSpeakActionHasASpeechSynthesizer": "creates speech synthesizers",
    "WorldEventEmptyFieldTests/testSpeakAGivenString": "runs the speech action",
}

SUITE_NAME = r"(?:net\.riverdark\.Atlantis\.profile\.[0-9a-f]{64}|[0-9A-F]{8}(?:-[0-9A-F]{4}){3}-[0-9A-F]{12})"


def disposable_domains(bundle_id, profile_suite, log):
    """The preference domains this run created: its own two, and those its tests logged."""
    logged = re.findall(rf"Atlantis test preferences: ({SUITE_NAME})$", log, re.MULTILINE)
    return list(dict.fromkeys(filter(None, (bundle_id, profile_suite, *logged))))


def remove_empty_preferences(domain, folder):
    """Remove the empty file that `defaults delete` leaves for a domain."""
    path = folder / f"{domain}.plist"
    try:
        if plistlib.loads(path.read_bytes()) == {}:
            path.unlink()
    except (FileNotFoundError, plistlib.InvalidFileException):
        pass


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("xctestrun", type=Path, help="Test configuration from build-for-testing")
    parser.add_argument("output", type=Path, help="New artifact directory outside the checkout")
    parser.add_argument("--build-log", required=True, type=Path, help="Log from build-for-testing")
    parser.add_argument("--revision", required=True, help="Git revision of the app sources under test")
    parser.add_argument(
        "--test", action="append", default=[], metavar="CLASS[/TEST]",
        help="Run only this class or test. Repeat for several. Naming an opt-in or speech test runs it.",
    )
    parser.add_argument(
        "--include-opt-in", action="store_true",
        help="Also run the opt-in tests in the selected classes, or in the full suite without --test.",
    )
    parser.add_argument(
        "--normal-launch", action="store_true",
        help="Run only the tests of a launch without a profile directory, in a disposable home folder.",
    )
    args = parser.parse_args()
    if args.normal_launch and (args.test or args.include_opt_in):
        parser.error("--normal-launch chooses its own tests")
    tests = []
    for test in args.test:
        # Accept the xcodebuild form too.
        test = test.removeprefix("AtlantisTests/")
        if not test or test.count("/") > 1 or "" in test.split("/"):
            parser.error(f"--test expects CLASS or CLASS/TEST, not {test!r}")
        if test in NORMAL_LAUNCH_TESTS:
            parser.error(f"{test} needs --normal-launch")
        tests.append(test)
    if args.normal_launch:
        tests = list(NORMAL_LAUNCH_TESTS)

    config = args.xctestrun.resolve()
    output = args.output.resolve()
    checkout = Path(__file__).resolve().parents[2]
    if output == checkout or checkout in output.parents:
        parser.error("output must be outside the checkout")
    if output.exists():
        parser.error(f"{output} already exists; give each run a new results directory")
    settings = plistlib.loads(config.read_bytes())
    target = settings["AtlantisTests"]
    expected_host = "__TESTROOT__/Debug/Atlantis.app"
    if target["TestHostPath"] != expected_host:
        parser.error(f"expected the Debug test host at {expected_host}")
    build_log = args.build_log.read_text(errors="replace")
    xcode_version = subprocess.check_output(["xcodebuild", "-version"], text=True).strip()

    output.mkdir()
    subprocess.run(["ditto", config.parent / "Debug", output / "Debug"], check=True)
    host_info = output / "Debug/Atlantis.app/Contents/Info.plist"
    plist = plistlib.loads(host_info.read_bytes())
    executable = host_info.parent / "MacOS" / plist["CFBundleExecutable"]
    architectures = subprocess.check_output(["lipo", "-archs", executable], text=True).split()
    bundle_id = f"net.riverdark.Atlantis.smoke.{uuid.uuid4().hex}"
    plist["CFBundleIdentifier"] = bundle_id
    host_info.write_bytes(plistlib.dumps(plist))

    profile = output / "profile"
    # Contains caches, and anything a test writes to the default storage folder.
    # macOS keeps preferences in the user's real home, so those are removed below.
    home = output / "home"
    (home / "Library/Preferences").mkdir(parents=True)
    target["TestHostBundleIdentifier"] = bundle_id
    target["CommandLineArguments"] = [] if args.normal_launch else ["--profile-directory", str(profile)]
    target["TestingEnvironmentVariables"]["ATLANTIS_SMOKE_BUNDLE_ID"] = bundle_id
    if not args.normal_launch:
        target["TestingEnvironmentVariables"]["ATLANTIS_SMOKE_PROFILE"] = str(profile)
    target["TestingEnvironmentVariables"]["CFFIXED_USER_HOME"] = str(home)
    staged_config = output / config.name
    staged_config.write_bytes(plistlib.dumps(settings))

    # An opt-in test or class runs when --test names it or a test in it,
    # or with --include-opt-in.
    def requested(entry):
        return any(test == entry or test.startswith(f"{entry}/") for test in tests)

    skipped = {**EXCLUDED_TESTS, **({} if args.normal_launch else NORMAL_LAUNCH_TESTS), **{
        test: reason for test, reason in OPT_IN_TESTS.items()
        if not requested(test) and not args.include_opt_in
    }, **{test: reason for test, reason in SPEECH_TESTS.items() if test not in tests}}

    log = output / "test.log"
    result = output / "Smoke.xcresult"
    command = [
        "xcodebuild", "-xctestrun", str(staged_config), "-destination", "platform=macOS",
        "-parallel-testing-enabled", "NO", "-resultBundlePath", str(result),
        *[f"-only-testing:AtlantisTests/{test}" for test in tests],
        *[f"-skip-testing:AtlantisTests/{test}" for test in skipped],
        "test-without-building",
    ]
    print(f"Running hosted Atlantis smoke tests. Log: {log}", flush=True)
    # Clean up after a terminated run too.
    signal.signal(signal.SIGTERM, lambda *_: exit(1))
    try:
        with log.open("w") as stream:
            completed = subprocess.run(command, stdout=stream, stderr=subprocess.STDOUT)
    finally:
        contents = log.read_text(errors="replace")
        match = re.search(
            r"Atlantis profile: preferences suite (net\.riverdark\.Atlantis\.profile\.[0-9a-f]{64}),"
            r" storage directory ([^\n]+)", contents,
        )
        profile_suite = match.group(1) if match else None
        started_profile = profile.is_dir() and match and Path(match.group(2).strip()).resolve() == profile
        # Only touch the domains belonging to this run.
        preferences = Path(pwd.getpwuid(os.getuid()).pw_dir) / "Library/Preferences"
        for domain in disposable_domains(bundle_id, profile_suite if started_profile else None, contents):
            subprocess.run(["defaults", "delete", domain], capture_output=True)
            remove_empty_preferences(domain, preferences)
    isolated = not match if args.normal_launch else started_profile

    summary = subprocess.run(
        ["xcrun", "xcresulttool", "get", "test-results", "summary", "--path", str(result)],
        capture_output=True, text=True,
    )
    report = {
        "revision": args.revision,
        "host_bundle_id": bundle_id,
        "app_version": plist.get("CFBundleShortVersionString"),
        "architectures": architectures,
        "xcode_version": xcode_version,
        "build_sdks": sorted(set(re.findall(r"MacOSX[\d.]+\.sdk", build_log))),
        "profile_directory": str(profile),
        "profile_suite": profile_suite,
        "normal_launch": args.normal_launch,
        "excluded_tests": EXCLUDED_TESTS,
        "tests": tests,
        "include_opt_in": args.include_opt_in,
        "skipped_opt_in_tests": sorted(set(skipped) & set(OPT_IN_TESTS)),
        "skipped_speech_tests": sorted(set(skipped) & set(SPEECH_TESTS)),
        "xcodebuild_exit_code": completed.returncode,
        "result_bundle": str(result),
    }
    if summary.returncode == 0:
        report["test_summary"] = json.loads(summary.stdout)
    (output / "capture.json").write_text(json.dumps(report, indent=2) + "\n")
    if not isolated:
        print("The test host did not start with the expected profile mode.", flush=True)
    return completed.returncode or (0 if isolated else 1)


if __name__ == "__main__":
    raise SystemExit(main())
