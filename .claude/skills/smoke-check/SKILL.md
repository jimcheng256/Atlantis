---
name: smoke-check
description: Build Atlantis and run its hosted XCTest suite through the smoke runner, getting back a short summary with line numbers into the logs. Use for every build or test verification in this repository, such as checking a fix, running one test class, confirming a test fails before a fix, or running the full suite before a commit, instead of calling xcodebuild or Tests/Smoke/run.py directly.
---

# Smoke check

`Tests/Smoke/check.py` builds the Debug app with full Xcode, runs
`Tests/Smoke/run.py` in a disposable profile, and prints only a summary
from `Tests/Smoke/summarize.py`. The full logs stay in a work directory
under `/tmp`. Read them only at the line numbers the summary gives.

Documentation/Testing.md ("Smoke runner", "Summarized runs") is the
reference. This skill is the working procedure.

## Commands

Run from the repository root. The script sets `DEVELOPER_DIR` to full
Xcode itself.

```sh
# Focused: one class, or one test.
python3 Tests/Smoke/check.py --test EventSystemTests
python3 Tests/Smoke/check.py --test WorldEventActionTests/testCopyAndMoveToSpawn

# Several classes at once.
python3 Tests/Smoke/check.py --test AMLParserTests --test ScriptBridgeAMLTests

# Full suite, without the opt-in classes. Required before committing a
# change to app logic.
python3 Tests/Smoke/check.py

# Rerun against the last build without rebuilding (tests only changed
# nothing, or you're rerunning a flaky test). Prints a new results-N.
python3 Tests/Smoke/check.py --reuse /tmp/atlantis-smoke.XXXX --test EventSystemTests

# Source changed since that build: rebuild into the same directory.
python3 Tests/Smoke/check.py --reuse /tmp/atlantis-smoke.XXXX --rebuild --test EventSystemTests

# Build only, to check compile errors and warnings.
python3 Tests/Smoke/check.py --build-only
```

The first output line names the work directory. Reuse it for later
runs in the same task, so each run costs one build at most.

`--include-opt-in` adds the opt-in tests listed in `OPT_IN_TESTS` in
`Tests/Smoke/run.py`. They're skipped by default because they're slow
or only matter for one area, like the world event condition and action
classes. Name an opt-in class with `--test` to run it.

The speech tests in `SPEECH_TESTS` run only when `--test` names each test
itself. Run them only when changing speech. The command is in
[Testing Atlantis](../../../Documentation/Testing.md#speech-tests).

`--normal-launch` runs only the few tests of Atlantis launched without a
profile directory. Use it after changing the default paths, the
Preferences window's frame or the Dock badge.

`--verbose` gives the full summary even for a green run.

## Order of work

1. Run the smallest relevant class or test first.
2. For a bug fix, run the new test against the old code first and see it
   fail, then apply the fix and see it pass.
3. If any app logic has changed, run the full suite once before
   committing. Otherwise, run any tests you changed.
4. If you changed `Tests/Smoke/summarize.py`, run its own tests:
   `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s Tests/Smoke -p 'test_summarize.py'`.

## Reading the result

Exit status: 0 means everything passed. 1 means a test failed, a test
didn't finish, the run didn't finish, or the summary's count disagrees
with XCTest's. 2 means the build failed.

A green run is a line or two:

```text
Build: OK, no Atlantis errors or compiler warnings. Log: /tmp/atlantis-smoke.X/build.log
Tests: PASSED. 291 passed; expected failures in 1 tests (#99 (1)). 111 s. Log:
  /tmp/atlantis-smoke.X/results-4/test.log (1,885 lines)
```

Report it as is. Don't open the logs.

Anything else gives the full form:

- `Classes (N): Name count Lfirst-Llast, ...`: where each class's
  output is in `test.log`.
- `Failed` and `Unfinished (crash or hang?)`: each test with its log
  range, then up to four assertion lines as `File.swift:line Lnnn:
  message`. The source line is where to look in the code. `Lnnn` is
  where the full message starts in `test.log`.
- `Skipped`: each skip with its reason, which should cite an issue.
- `Expected failures by issue`: how many tests each known bug affects.
- `Expected failures without an issue number`: a test that marks a bug
  without citing it. File or find the issue and cite it in the
  `XCTExpectFailure` reason.
- `Count mismatch`: the summarizer missed tests. Treat the run as
  unverified, and fix the parser (see the test-log-summary skill).
- `Build: FAILED` or `Warning:` lines: errors and Atlantis compiler
  warnings with `File:line Lnnn`. Atlantis keeps zero compiler warnings
  of its own. Lemuria's are excluded.

## Drilling in

Read only the lines the summary names, a bounded range at a time:

```sh
sed -n '66300,66330p' /tmp/atlantis-smoke.X/results-1/test.log | cut -c1-300
```

Start with about 30 lines around the `Lnnn` of the first assertion. Use
the test's `Lstart-Lend` range only if that isn't enough, and keep `cut`
on: app output can include very long lines. Don't `cat` or grep a
whole `test.log` or `build.log`. They reach hundreds of thousands of
lines.

## Rules that still apply

- Test only in the disposable profile the runner creates. Never point
  tests at the regular Atlantis profile.
- Keep work directories, captures and logs under `/tmp`, outside the
  checkout. Don't commit them.
- Atlantis refuses to host tests without isolated data, so tests can't
  run from Xcode, Xcode MCP or a plain `xcodebuild test`. Use this script.
- Mark a known bug in a test with `XCTExpectFailure("#NN: ...")`. If the
  bug throws an Objective-C exception, skip before the trigger with
  `XCTSkip("#NN: ...")`, or run it inside an XCTest assertion, which
  catches the exception.
