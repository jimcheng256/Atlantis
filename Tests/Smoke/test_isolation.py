"""Checks that a hosted test run cannot use the regular Atlantis data.

Compiles Core/AtlantisProfile.m into a small program that only reports what
Atlantis would do at launch. It never opens preferences or worlds.

    PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s Tests/Smoke -p 'test_isolation.py'
"""

import os
import plistlib
import subprocess
import tempfile
import unittest
from pathlib import Path

import run

ROOT = Path(__file__).resolve().parents[2]
REGULAR_ID = "net.riverdark.Atlantis"
STAGED_ID = f"{REGULAR_ID}.smoke.{'0' * 32}"

PROGRAM = r"""
#import "AtlantisProfile.h"
int main(int argc, char *argv[])
{
    @autoreleasepool {
        NSProcessInfo *process = [NSProcessInfo processInfo];
        NSError *error = nil;
        NSString *identifier = [process.environment objectForKey:@"TEST_BUNDLE_ID"];
        if (!RDConfigureAtlantisProfile(process.arguments, &error) ||
            !RDAtlantisCheckTestIsolation(process.environment, identifier, &error)) {
            fprintf(stderr, "%s\n", error.localizedDescription.UTF8String);
            return 1;
        }
        printf("%s\n", RDAtlantisStoragePath(@"worlds").UTF8String);
    }
    return 0;
}
"""


class LaunchTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.directory = tempfile.TemporaryDirectory()
        cls.addClassCleanup(cls.directory.cleanup)
        cls.work = Path(cls.directory.name).resolve()
        source = cls.work / "main.m"
        source.write_text(PROGRAM)
        cls.program = cls.work / "launch"
        subprocess.run([
            "xcrun", "clang", "-fno-objc-arc", "-framework", "Foundation", f"-I{ROOT / 'Core'}",
            str(ROOT / "Core/AtlantisProfile.m"), str(source), "-o", str(cls.program),
        ], check=True)

    def launch(self, *arguments, identifier=REGULAR_ID, **environment):
        inherited = {key: value for key, value in os.environ.items()
                     if not key.startswith("XC") and key != "CFFIXED_USER_HOME"}
        return subprocess.run(
            [str(self.program), *arguments], capture_output=True, text=True,
            env={**inherited, "TEST_BUNDLE_ID": identifier, **environment})

    def test_normal_launch_uses_the_regular_storage(self):
        result = self.launch()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.strip(),
                         str(Path.home() / "Library/Application Support/Atlantis/worlds"))

    def test_test_host_without_isolation_is_refused(self):
        for marker in ("XCTestBundlePath", "XCTestConfigurationFilePath"):
            with self.subTest(marker):
                result = self.launch(**{marker: ""})
                self.assertEqual(result.returncode, 1)
                self.assertIn("Tests/Smoke/check.py", result.stderr)
                self.assertEqual(result.stdout, "")

    def test_test_host_with_a_profile_is_allowed(self):
        profile = self.work / "profile"
        result = self.launch("--profile-directory", str(profile), XCTestBundlePath="x")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(Path(result.stdout.strip()).resolve(), profile / "worlds")

    def test_normal_launch_test_host_needs_its_own_home_and_identifier(self):
        home = str(self.work / "home")
        allowed = self.launch(identifier=STAGED_ID, XCTestBundlePath="x", CFFIXED_USER_HOME=home)
        self.assertEqual(allowed.returncode, 0, allowed.stderr)
        self.assertEqual(Path(allowed.stdout.strip()).resolve(),
                         Path(home) / "Library/Application Support/Atlantis/worlds")
        self.assertEqual(self.launch(identifier=STAGED_ID, XCTestBundlePath="x").returncode, 1)
        self.assertEqual(self.launch(XCTestBundlePath="x", CFFIXED_USER_HOME=home).returncode, 1)
        # An unchanged home is not isolation.
        self.assertEqual(self.launch(identifier=STAGED_ID, XCTestBundlePath="x",
                                     CFFIXED_USER_HOME=str(Path.home())).returncode, 1)


class CleanupTests(unittest.TestCase):
    def test_finds_only_domains_named_by_the_run(self):
        profile = f"{REGULAR_ID}.profile.{'a' * 64}"
        other = f"{REGULAR_ID}.profile.{'b' * 64}"
        suite = "094413C5-23C7-4622-8F0E-08A74BCE611E"
        log = (
            f"2026 Atlantis[1:2] Atlantis profile: preferences suite {profile}, storage directory /tmp/p\n"
            f"2026 Atlantis[1:2] Atlantis test preferences: {suite}\n"
            f"2026 Atlantis[1:2] Atlantis test preferences: {other}\n"
            f"2026 Atlantis[1:2] Atlantis test preferences: {REGULAR_ID}\n"
            f"2026 Atlantis[1:2] Atlantis test preferences: ../{suite}\n"
            "2026 Atlantis[1:2] Atlantis test preferences: com.apple.finder\n"
        )
        self.assertEqual(run.disposable_domains(STAGED_ID, profile, log),
                         [STAGED_ID, profile, suite, other])
        self.assertEqual(run.disposable_domains(STAGED_ID, None, ""), [STAGED_ID])

    def test_removes_only_empty_preference_files(self):
        with tempfile.TemporaryDirectory() as name:
            folder = Path(name)
            (folder / "empty.plist").write_bytes(plistlib.dumps({}))
            (folder / "full.plist").write_bytes(plistlib.dumps({"key": 1}))
            (folder / "broken.plist").write_bytes(b"not a plist")
            for domain in ("empty", "full", "broken", "missing"):
                run.remove_empty_preferences(domain, folder)
            self.assertEqual(sorted(path.name for path in folder.iterdir()), ["broken.plist", "full.plist"])


if __name__ == "__main__":
    unittest.main()
