#!/usr/bin/env python3
"""Build, run the smoke tests, and print only a summary.

Wraps the steps in Documentation/Testing.md: build-for-testing with full
Xcode, Tests/Smoke/run.py in a disposable profile, and the build-log
warning check. The full logs stay in the work directory; the output is the
summary from summarize.py, with line numbers into those logs.

    python3 Tests/Smoke/check.py                      # full suite, new work directory
    python3 Tests/Smoke/check.py --test EventSystemTests --test WorldEventActionTests
    python3 Tests/Smoke/check.py --reuse /tmp/atlantis-smoke.ABC123 --test AMLParserTests

--reuse runs again against an existing work directory's build, without
rebuilding, in a new results directory. Use --rebuild with --reuse to
rebuild into that directory first. Exits like summarize.py.
"""

import argparse
import os
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DEVELOPER_DIR = "/Applications/Xcode.app/Contents/Developer"


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--test", action="append", default=[], metavar="CLASS[/TEST]",
                        help="Run only this class or test; repeatable. Passed to run.py.")
    parser.add_argument("--include-opt-in", action="store_true", help="Passed to run.py.")
    parser.add_argument("--normal-launch", action="store_true", help="Passed to run.py.")
    parser.add_argument("--reuse", type=Path, metavar="WORK_DIR",
                        help="Use this work directory's build instead of building in a new one.")
    parser.add_argument("--rebuild", action="store_true", help="With --reuse, build again first.")
    parser.add_argument("--build-only", action="store_true", help="Build and summarize the build only.")
    parser.add_argument("--verbose", action="store_true",
                        help="Give the full summary even when everything passed.")
    args = parser.parse_args()

    env = dict(os.environ, PYTHONDONTWRITEBYTECODE="1")
    env.setdefault("DEVELOPER_DIR", DEVELOPER_DIR)
    work = args.reuse or Path(tempfile.mkdtemp(prefix="atlantis-smoke.", dir="/tmp"))
    build_log = work / "build.log"
    print(f"Work directory: {work}", flush=True)

    if not args.reuse or args.rebuild:
        with build_log.open("w") as stream:
            subprocess.run([
                "xcodebuild", "-project", str(ROOT / "Atlantis.xcodeproj"), "-scheme", "Atlantis",
                "-configuration", "Debug", "-destination", "platform=macOS",
                "-derivedDataPath", str(work / "DerivedData"), "CODE_SIGNING_ALLOWED=NO",
                "build-for-testing",
            ], cwd=ROOT, env=env, stdout=stream, stderr=subprocess.STDOUT)
    elif not build_log.exists():
        parser.error(f"{work} has no build.log; build first")

    summarize = [sys.executable, str(ROOT / "Tests/Smoke/summarize.py")] + (["--verbose"] if args.verbose else [])
    build_status = subprocess.run([*summarize, "--build-log", str(build_log)], env=env).returncode
    if build_status or args.build_only:
        return build_status

    xctestruns = sorted((work / "DerivedData/Build/Products").glob("*.xctestrun"))
    if len(xctestruns) != 1:
        print(f"Expected one .xctestrun in {work}/DerivedData/Build/Products, found {len(xctestruns)}")
        return 2
    index = 1
    while (work / f"results-{index}").exists():
        index += 1
    results = work / f"results-{index}"
    revision = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
    command = [sys.executable, str(ROOT / "Tests/Smoke/run.py"), str(xctestruns[0]), str(results),
               "--build-log", str(build_log), "--revision", revision]
    command += [f"--test={test}" for test in args.test]
    if args.include_opt_in:
        command.append("--include-opt-in")
    if args.normal_launch:
        command.append("--normal-launch")
    runner = subprocess.run(command, cwd=ROOT, env=env, capture_output=True, text=True)
    if not (results / "test.log").exists():
        print(f"run.py exited {runner.returncode} without a test log:")
        print("\n".join((runner.stdout + runner.stderr).strip().splitlines()[-15:]))
        return 1

    status = subprocess.run([*summarize, str(results)], env=env).returncode
    if runner.returncode and not status:
        # The runner also fails when the app didn't start in the expected profile mode.
        print(f"run.py exited {runner.returncode} although every test passed; see {results}/capture.json")
        status = 1
    return status


if __name__ == "__main__":
    sys.exit(main())
