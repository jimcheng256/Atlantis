---
name: test-log-summary
description: Summarize an existing Atlantis test run or build log, such as a results directory from Tests/Smoke/run.py, a test.log, or a build.log from xcodebuild, into a short report with line numbers, instead of reading or grepping the whole log. Also covers fixing Tests/Smoke/summarize.py when its count disagrees with XCTest's or a log format changes.
---

# Test log summary

`Tests/Smoke/summarize.py` turns an xcodebuild test log, and optionally a
build log, into a short deterministic report. The smoke-check skill
runs it automatically. Use this skill when the logs already exist: from
a run someone else started, an older work directory, or a raw
`xcodebuild test` you ran yourself.

## Commands

```sh
# A results directory from run.py, or check.py's results-N.
python3 Tests/Smoke/summarize.py /tmp/atlantis-smoke.X/results-1

# A test.log anywhere, plus its build log.
python3 Tests/Smoke/summarize.py path/to/test.log --build-log path/to/build.log

# The build log only.
python3 Tests/Smoke/summarize.py --build-log /tmp/atlantis-smoke.X/build.log

# The full form even when everything passed.
python3 Tests/Smoke/summarize.py /tmp/atlantis-smoke.X/results-1 --verbose
```

Set `PYTHONDONTWRITEBYTECODE=1` when running it from the checkout, so no
`__pycache__` lands in `Tests/Smoke`.

Exit status: 0 passed, 1 a test failed or the run is incomplete or
miscounted, 2 the build failed.

## What it reads

Only the logs. It never runs tests or touches the profile.

- Test cases: `Test Case '-[AtlantisTests.Class test]' started|passed|failed|skipped`.
  Objective-C tests appear without the `AtlantisTests.` prefix.
- Assertion lines: `File.swift:NN: error: -[... test] : message`.
- Expected failures: `File.swift:NN: Expected failure in -[...]: message`,
  with the `Reason: (#NN: ...)` sometimes on a later line.
- Skips: `... : Test skipped - reason`.
- The suite's final `Executed N tests, with S tests skipped and F failures`.
  The summary must agree with it.
- Crashes: a test that started and never finished, and lines mentioning
  an unexpected exit or crash.
- Build: `path:line:col: warning|error:` outside `/Lemuria/`, other
  warning lines by line number, and `** TEST BUILD SUCCEEDED **`.

For the output format and how to drill into a failure with bounded
`sed -n` ranges, see the smoke-check skill. The same rules apply: read
only the lines named, and never the whole log.

## When the summary looks wrong

A `Count mismatch` line, a failed test with "no assertion lines found",
or a crash the summary doesn't show all mean the parser missed a format.
To fix it:

1. Find the unrecognized lines by reading a bounded range around the
   test the summary names (`Lstart-Lend`). Don't scan the whole log.
2. Add a short synthetic example of that format to
   `Tests/Smoke/test_summarize.py` and see the new test fail.
3. Adjust the regular expressions in `Tests/Smoke/summarize.py`.
4. Run its tests:
   `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s Tests/Smoke -p 'test_summarize.py'`.
5. Run the summarizer on the real log again and check the count matches.

Keep the output deterministic, with no timestamps or ordering that
depends on anything but the log. Keep a green run to a line or two.
