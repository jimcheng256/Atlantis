#!/usr/bin/env python3
"""Checks summarize.py against small synthetic logs in the formats xcodebuild writes.

    PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s Tests/Smoke -p 'test_summarize.py'
"""

import tempfile
import unittest
from pathlib import Path

import summarize

PASSING = """\
Test Suite 'Selected tests' started at 2026-12-08 22:16:50.831.
Test Case '-[AMLParserTests testUnterminatedTagIsKeptAsText]' started.
Test Case '-[AMLParserTests testUnterminatedTagIsKeptAsText]' passed (0.010 seconds).
Test Case '-[AtlantisTests.WorldEventActionTests testCopyAndMoveToSpawn]' started.
noise from the app
Test Case '-[AtlantisTests.WorldEventActionTests testCopyAndMoveToSpawn]' passed (1.500 seconds).
Test Case '-[AtlantisTests.WorldEventActionTests testTwoRegexReplacementsInOneEvent]' started.
WorldEventActionTests.swift:228: Expected failure in -[AtlantisTests.WorldEventActionTests testTwoRegexReplacementsInOneEvent]: XCTAssertTrue failed - %% Connecting
second line of the message
Reason: (#51: the second replacement uses offsets from before the first)
Test Case '-[AtlantisTests.WorldEventActionTests testTwoRegexReplacementsInOneEvent]' passed (1.000 seconds).
Test Case '-[AtlantisTests.WorldEventActionTests testSetVariableWithAnUnsetNameOrValue]' started.
/Users/x/Tests/AtlantisTests/WorldEventActionTests.swift:610: -[AtlantisTests.WorldEventActionTests testSetVariableWithAnUnsetNameOrValue] : Test skipped - #81: a missing name throws
Test Case '-[AtlantisTests.WorldEventActionTests testSetVariableWithAnUnsetNameOrValue]' skipped (0.500 seconds).
\t Executed 4 tests, with 1 test skipped and 1 failure (0 unexpected) in 3.010 (3.020) seconds
"""

FAILING = """\
Test Case '-[AtlantisTests.WorldEventConditionTests testWorldIdleFiresAfterAQuietInterval]' started.
/Users/x/Tests/AtlantisTests/WorldEventConditionTests.swift:230: error: -[AtlantisTests.WorldEventConditionTests testWorldIdleFiresAfterAQuietInterval] : XCTAssertNil failed: "timer" - idle fired
Test Case '-[AtlantisTests.WorldEventConditionTests testWorldIdleFiresAfterAQuietInterval]' failed (4.000 seconds).
Test Case '-[EventSystemTests testOptionParsing]' started.
/Users/x/Tests/AtlantisTests/EventSystemTests.m:330: error: -[EventSystemTests testOptionParsing] : ((value) equal to (@"3")) failed
Test Case '-[EventSystemTests testOptionParsing]' failed (0.100 seconds).
\t Executed 2 tests, with 2 failures (0 unexpected) in 4.100 (4.110) seconds
Testing failed:
\tWorldEventConditionTests.testWorldIdleFiresAfterAQuietInterval() failed
** TEST EXECUTE FAILED **
"""

CRASHED = """\
Test Case '-[AtlantisTests.WorldEventActionTests testCopyAndMoveToSpawn]' started.
Atlantis (12345) crashed: Restarting after unexpected exit, crash, or test timeout
"""


class SummarizeTests(unittest.TestCase):
    def summarize(self, text, verbose=False):
        with tempfile.TemporaryDirectory() as directory:
            log = Path(directory) / "test.log"
            log.write_text(text)
            out = []
            status = summarize.summarize_tests(log, out, verbose)
        return status, "\n".join(out)

    def test_green_run_is_brief(self):
        status, text = self.summarize(PASSING)
        self.assertEqual(status, 0, text)
        self.assertTrue(text.startswith("Tests: PASSED. 3 passed, 1 skipped (#81 (1)); expected failures in 1 tests"
                                        " (#51 (1))."), text)
        self.assertLessEqual(len(text.splitlines()), 2, text)
        self.assertNotIn("Classes", text)

    def test_untracked_expected_failure_gives_the_full_form(self):
        status, text = self.summarize(PASSING.replace("Reason: (#51: the", "Reason: (the"))
        self.assertEqual(status, 0, text)
        self.assertIn("Classes (2):", text)
        self.assertIn("Expected failures without an issue number (1):", text)

    def test_verbose_run_is_one_line_per_class_group(self):
        status, text = self.summarize(PASSING, verbose=True)
        self.assertEqual(status, 0, text)
        self.assertIn("Tests: PASSED. 4 run: 3 passed, 1 skipped, 0 failed.", text)
        self.assertIn("AMLParserTests 1 L2-3", text)
        self.assertIn("WorldEventActionTests 3 L4-14", text)
        self.assertIn("testSetVariableWithAnUnsetNameOrValue L13: #81: a missing name throws", text)
        self.assertIn("#51 (1)", text, "the reason on a later line is found")
        self.assertNotIn("noise from the app", text)
        self.assertNotIn("without an issue number", text)

    def test_failures_list_source_and_log_lines(self):
        status, text = self.summarize(FAILING)
        self.assertEqual(status, 1)
        self.assertIn("Tests: FAILED. 2 run: 0 passed, 0 skipped, 2 failed.", text)
        self.assertIn("WorldEventConditionTests/testWorldIdleFiresAfterAQuietInterval  L1-3", text)
        self.assertIn('WorldEventConditionTests.swift:230 L2: XCTAssertNil failed: "timer" - idle fired', text)
        self.assertIn("EventSystemTests/testOptionParsing  L4-6", text)
        self.assertIn("EventSystemTests.m:330 L5:", text)
        self.assertIn("xcodebuild 'Testing failed:' at L8", text)

    def test_crash_leaves_the_test_unfinished(self):
        status, text = self.summarize(CRASHED)
        self.assertEqual(status, 1)
        self.assertIn("Unfinished (crash or hang?) (1):", text)
        self.assertIn("crash or unexpected exit at L2", text)
        self.assertIn("the run did not finish", text)

    def test_run_with_no_tests_fails(self):
        status, text = self.summarize("\t Executed 0 tests, with 0 failures (0 unexpected) in 0.000 (0.001) seconds\n")
        self.assertEqual(status, 1)
        self.assertIn("Tests: FAILED. 0 run", text)
        self.assertIn("No tests ran.", text)

    def test_count_mismatch_fails(self):
        status, text = self.summarize(PASSING.replace("Executed 4 tests", "Executed 5 tests"))
        self.assertEqual(status, 1)
        self.assertIn("Count mismatch: XCTest reported 5 tests", text)

    def test_build_log_lists_atlantis_diagnostics_only(self):
        with tempfile.TemporaryDirectory() as directory:
            log = Path(directory) / "build.log"
            log.write_text(
                "/Users/x/Lemuria/Thing.m:1:2: warning: old lemuria warning\n"
                "/Users/x/Atlantis/Core/A.m:10:5: warning: unused variable 'x'\n"
                "/Users/x/Atlantis/Core/A.m:10:5: warning: unused variable 'x'\n"
                "** TEST BUILD SUCCEEDED **\n")
            out = []
            status = summarize.summarize_build(log, out)
            clean = []
            log.write_text("/Users/x/Lemuria/Thing.m:1:2: warning: old lemuria warning\n** TEST BUILD SUCCEEDED **\n")
            summarize.summarize_build(log, clean)
        text = "\n".join(out)
        self.assertEqual(len(clean), 1)
        self.assertIn("Build: OK, no Atlantis errors or compiler warnings.", clean[0])
        self.assertEqual(status, 0)
        self.assertIn("0 errors, 1 Atlantis compiler warnings", text)
        self.assertIn("Warning: A.m:10 L2: unused variable 'x'", text)
        self.assertNotIn("lemuria", text)


if __name__ == "__main__":
    unittest.main()
