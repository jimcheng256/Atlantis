#!/usr/bin/env python3
"""Summarize a smoke run's test.log, and optionally its build.log.

A fully green run, with no untracked expected failures, is reduced to a line
or two: totals, and the issues behind skipped tests and expected failures.
Otherwise passing tests are reduced to one line per class, with line ranges
into test.log, and failures, crashes, skipped tests and expected failures are
listed with their line numbers. --verbose always gives the full form. The
output is deterministic: it depends only on the logs.

    python3 Tests/Smoke/summarize.py RESULTS_DIR [--build-log BUILD_LOG] [--verbose]

RESULTS_DIR is the runner's output directory, or a test.log path.
Exits 0 if every test passed, 1 if any failed or the run didn't finish,
and 2 if the build log has errors.
"""

import argparse
import re
import sys
import textwrap
from collections import OrderedDict
from pathlib import Path

CASE = re.compile(r"^Test Case '-\[(?:AtlantisTests\.)?(\w+) (\w+)\]' (started|passed|failed|skipped)"
                  r"(?: \(([\d.]+) seconds\))?")
SUITE_DONE = re.compile(r"^\s*Executed (\d+) tests?, with (?:(\d+) tests? skipped and )?(\d+) failures? "
                        r"\((\d+) unexpected\) in ([\d.]+)")
ISSUE_LINE = re.compile(r"^(?:\S*/)?(\w+\.(?:swift|m|mm)):(\d+):(?: error:)? (?:-\[(?:AtlantisTests\.)?\w+ \w+\] : )?(.*)$")
EXPECTED = re.compile(r"^(?:\S*/)?(\w+\.(?:swift|m|mm)):(\d+): Expected failure in -\[(?:AtlantisTests\.)?(\w+) (\w+)\]: (.*)$")
SKIP_REASON = re.compile(r"Test skipped - (.*)$")
ISSUE_REF = re.compile(r"Reason: \(([^)]*)")
CRASH = re.compile(r"Restarting after unexpected exit|crashed|Test crashed|unexpected exit", re.I)
COMPILER_DIAG = re.compile(r"^(/\S+?):(\d+):(\d+): (warning|error): (.*)$")

WIDTH = 100
DETAIL_CHARS = 240
DETAIL_LINES = 4


def trim(text, limit=DETAIL_CHARS):
    text = text.strip()
    return text if len(text) <= limit else text[:limit - 1] + "…"


class Test:
    def __init__(self, cls, name, start):
        self.cls, self.name, self.start = cls, name, start
        self.end = None
        self.status = None
        self.seconds = None
        self.issues = []          # (log line, source, source line, message)
        self.expected = []        # (log line, issue reason or None)
        self.skip_reason = None
        self.crash_lines = []

    @property
    def label(self):
        return f"{self.cls}/{self.name}"


def parse_tests(lines):
    tests = OrderedDict()
    current = None
    totals = None
    testing_failed = None
    for number, line in enumerate(lines, 1):
        case = CASE.match(line)
        if case:
            cls, name, state, seconds = case.groups()
            if state == "started":
                current = Test(cls, name, number)
                tests[(cls, name, number)] = current
            elif current and (current.cls, current.name) == (cls, name):
                current.status, current.end = state, number
                current.seconds = float(seconds) if seconds else None
                current = None
            continue
        done = SUITE_DONE.match(line)
        if done:
            totals = (number, done.groups())
        if line.startswith("Testing failed:") and testing_failed is None:
            testing_failed = number
        if current is None:
            continue
        expected = EXPECTED.match(line)
        if expected:
            reason = ISSUE_REF.search(line)
            current.expected.append((number, reason.group(1) if reason else None))
            continue
        if current.expected and ISSUE_REF.search(line) and current.expected[-1][1] is None:
            # The reason follows a multi-line assertion message.
            current.expected[-1] = (current.expected[-1][0], ISSUE_REF.search(line).group(1))
            continue
        skipped = SKIP_REASON.search(line)
        if skipped and f"{current.cls} {current.name}]" in line:
            current.skip_reason = (number, skipped.group(1))
            continue
        issue = ISSUE_LINE.match(line)
        if issue and f"{current.cls} {current.name}]" in line:
            source, source_line, message = issue.groups()
            current.issues.append((number, source, source_line, message))
            continue
        if CRASH.search(line):
            current.crash_lines.append(number)
    return list(tests.values()), totals, testing_failed


def issue_key(reason):
    if not reason:
        return None
    ref = re.match(r"(#\d+)", reason.strip())
    return ref.group(1) if ref else None


def issue_counts(groups):
    """'#12 (8), #44 (1)' for a mapping of issue number to tests, in issue order."""
    return ", ".join(f"{key} ({len(group)})" for key, group in
                     sorted(groups.items(), key=lambda item: int(item[0][1:])))


def summarize_tests(log_path, out, verbose=False):
    lines = log_path.read_text(errors="replace").splitlines()
    tests, totals, testing_failed = parse_tests(lines)
    failed = [t for t in tests if t.status == "failed"]
    unfinished = [t for t in tests if t.status is None]
    skipped = [t for t in tests if t.status == "skipped"]
    passed = [t for t in tests if t.status == "passed"]
    seconds = sum(t.seconds or 0 for t in tests)
    expected_tests = [t for t in tests if t.expected]

    ok = not failed and not unfinished and testing_failed is None and totals is not None and bool(tests)
    mismatch = None
    if totals is not None:
        number, (executed, executed_skipped, _, _, _) = totals
        if int(executed) != len(tests) or int(executed_skipped or 0) != len(skipped):
            ok = False
            mismatch = (f"Count mismatch: XCTest reported {executed} tests and {executed_skipped or 0} skipped "
                        f"at L{number}; this summary parsed {len(tests)} and {len(skipped)}. Check the log.")

    by_issue, untracked = OrderedDict(), []
    for test in expected_tests:
        keys = {issue_key(reason) for _, reason in test.expected}
        if None in keys:
            untracked.append(test)
        for key in sorted(k for k in keys if k):
            by_issue.setdefault(key, []).append(test)
    skipped_by_issue, skipped_untracked = OrderedDict(), 0
    for test in skipped:
        key = issue_key(test.skip_reason[1] if test.skip_reason else None)
        if key:
            skipped_by_issue.setdefault(key, []).append(test)
        else:
            skipped_untracked += 1

    if ok and not untracked and not verbose:
        # A green run: totals, and what's known to be broken, in a line or two.
        parts = [f"Tests: PASSED. {len(passed)} passed"]
        if skipped:
            refs = issue_counts(skipped_by_issue)
            extra = f", {skipped_untracked} without an issue" if skipped_untracked else ""
            parts.append(f", {len(skipped)} skipped" + (f" ({refs}{extra})" if refs else ""))
        if expected_tests:
            parts.append(f"; expected failures in {len(expected_tests)} tests ({issue_counts(by_issue)})")
        parts.append(f". {seconds:.0f} s. Log: {log_path} ({len(lines):,} lines)")
        out.append(textwrap.fill("".join(parts), WIDTH, subsequent_indent="  ", break_long_words=False, break_on_hyphens=False))
        return 0

    header = len(out)
    out.append(f"Tests: {'PASSED' if ok else 'FAILED'}. {len(tests)} run: {len(passed)} passed, "
               f"{len(skipped)} skipped, {len(failed)} failed"
               + (f", {len(unfinished)} unfinished" if unfinished else "")
               + f". {sum(len(t.expected) for t in tests)} expected failures in {len(expected_tests)} tests."
               + f" {seconds:.0f} s.")
    out.append(f"Log: {log_path} ({len(lines):,} lines)")
    if totals is None:
        out.append("No final 'Executed N tests' line: the run did not finish. See the end of the log.")
    elif not tests:
        out.append("No tests ran. Check the --test names, and whether an opt-in or excluded entry skipped them.")
    if mismatch:
        out.append(mismatch)

    classes = OrderedDict()
    for test in tests:
        entry = classes.setdefault(test.cls, [0, test.start, test.end or test.start])
        entry[0] += 1
        entry[2] = max(entry[2], test.end or test.start)
    spans = ", ".join(f"{cls} {count} L{first}-{last}" for cls, (count, first, last) in classes.items())
    if classes:
        out.append(textwrap.fill(f"Classes ({len(classes)}): {spans}", WIDTH, subsequent_indent="  ", break_long_words=False, break_on_hyphens=False))

    for title, group in (("Failed", failed), ("Unfinished (crash or hang?)", unfinished)):
        if not group:
            continue
        out.append(f"{title} ({len(group)}):")
        for test in group:
            out.append(f"  {test.label}  L{test.start}-{test.end or '?'}")
            for number, source, source_line, message in test.issues[:DETAIL_LINES]:
                out.append(f"    {source}:{source_line} L{number}: {trim(message)}")
            if len(test.issues) > DETAIL_LINES:
                rest = test.issues[DETAIL_LINES:]
                out.append(f"    +{len(rest)} more at L{', L'.join(str(i[0]) for i in rest)}")
            if test.crash_lines:
                out.append(f"    crash or unexpected exit at L{', L'.join(map(str, test.crash_lines[:5]))}")
            if not test.issues and not test.crash_lines:
                out.append("    no assertion lines found; read the range above")

    if testing_failed:
        block = [l for l in lines[testing_failed:testing_failed + 12] if l.strip()]
        out.append(f"xcodebuild 'Testing failed:' at L{testing_failed}:")
        out.extend(f"  {trim(l, 160)}" for l in block[:8])

    if skipped:
        out.append(f"Skipped ({len(skipped)}):")
        for test in skipped:
            where, reason = test.skip_reason or (test.start, "no reason given")
            out.append(f"  {test.label} L{where}: {trim(reason, 140)}")

    if expected_tests:
        out.append(textwrap.fill(f"Expected failures by issue (tests): {issue_counts(by_issue) or 'none'}", WIDTH,
                                 subsequent_indent="  ", break_long_words=False, break_on_hyphens=False))
        if untracked:
            out.append(f"Expected failures without an issue number ({len(untracked)}):")
            for test in untracked:
                first = next(n for n, reason in test.expected if issue_key(reason) is None)
                out.append(f"  {test.label} L{first}")
    return 0 if ok else 1


def summarize_build(build_log, out, verbose=False):
    lines = build_log.read_text(errors="replace").splitlines()
    errors, warnings, other_warnings = OrderedDict(), OrderedDict(), []
    for number, line in enumerate(lines, 1):
        diag = COMPILER_DIAG.match(line)
        if diag:
            path, line_no, column, kind, message = diag.groups()
            if "/Lemuria/" in path:
                continue
            key = (path, line_no, message)
            (errors if kind == "error" else warnings).setdefault(key, number)
        elif " error:" in line or line.startswith("error:"):
            errors.setdefault(("", "", line.strip()), number)
        elif "warning:" in line and "/Lemuria/" not in line:
            other_warnings.append(number)
    succeeded = any("** TEST BUILD SUCCEEDED **" in l or "** BUILD SUCCEEDED **" in l for l in lines)
    if succeeded and not errors and not warnings and not verbose:
        out.append(f"Build: OK, no Atlantis errors or compiler warnings. Log: {build_log}")
        return 0
    out.append(f"Build: {'OK' if succeeded and not errors else 'FAILED'}. "
               f"{len(errors)} errors, {len(warnings)} Atlantis compiler warnings"
               f" ({len(other_warnings)} other warning lines"
               + (f" at L{', L'.join(map(str, other_warnings[:8]))}" if other_warnings else "")
               + ", Lemuria excluded). "
               f"Log: {build_log} ({len(lines):,} lines)")
    for label, group in (("Error", errors), ("Warning", warnings)):
        for (path, line_no, message), number in list(group.items())[:20]:
            where = f"{Path(path).name}:{line_no} " if path else ""
            out.append(f"  {label}: {where}L{number}: {trim(message, 200)}")
        if len(group) > 20:
            out.append(f"  +{len(group) - 20} more {label.lower()}s")
    return 2 if errors or not succeeded else 0


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("results", type=Path, nargs="?", help="Runner output directory or test.log")
    parser.add_argument("--build-log", type=Path, help="Also summarize this build log")
    parser.add_argument("--verbose", action="store_true",
                        help="Give the full summary even when everything passed")
    args = parser.parse_args()
    if not args.results and not args.build_log:
        parser.error("give a results directory, a build log, or both")

    out, status = [], 0
    if args.build_log:
        status = max(status, summarize_build(args.build_log, out, args.verbose))
    if args.results:
        log = args.results / "test.log" if args.results.is_dir() else args.results
        status = max(status, summarize_tests(log, out, args.verbose))
    print("\n".join(out))
    return status


if __name__ == "__main__":
    sys.exit(main())
