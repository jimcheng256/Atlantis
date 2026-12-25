"""Exercise the startup preference migration with disposable preferences."""

from pathlib import Path
import os
import re
import subprocess
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[2] / "Core/RDAtlantisMainController.m"

PROBE = r'''
#import <Foundation/Foundation.h>

static NSUserDefaults *prefs;
static BOOL profile;
static NSUserDefaults *RDAtlantisDefaults(void) { return prefs; }
static BOOL RDAtlantisHasProfile(void) { return profile; }

static void migrate(void) {
    MIGRATION
}

int main(int argc, char **argv) {
    @autoreleasepool {
        // A path keeps the file out of ~/Library/Preferences.
        NSString *suite = @(argv[1]);
        prefs = [[NSUserDefaults alloc] initWithSuiteName:suite];
        NSArray *keys = @[@"atlantis.network.drop", @"atlantis.network.compress", @"atlantis.startup.openBook"];
        for (NSNumber *hasProfile in @[@NO, @YES]) {
            profile = hasProfile.boolValue;
            for (id version in @[[NSNull null], @0, @64, @70, @77, @106, @2147483648LL, @4294967296LL]) {
                for (NSNumber *populated in @[@NO, @YES]) {
                    [prefs removePersistentDomainForName:suite];
                    if (version != [NSNull null])
                        [prefs setInteger:[version integerValue] forKey:@"RDAtlantisVersion"];
                    if (populated.boolValue) {
                        [prefs setObject:@"present" forKey:@"existing-setting"];
                        for (NSString *key in keys) [prefs setBool:NO forKey:key];
                    }
                    migrate();
                    NSMutableString *result = [NSMutableString string];
                    for (NSString *key in keys) {
                        id value = [prefs objectForKey:key];
                        [result appendString:value ? ([value boolValue] ? @"Y" : @"N") : @"-"];
                    }
                    if (populated.boolValue && ![[prefs stringForKey:@"existing-setting"] isEqual:@"present"])
                        [result appendString:@" lost"];
                    printf("%s\n", result.UTF8String);
                }
            }
        }
        [prefs removePersistentDomainForName:suite];
        [prefs release];
    }
}
'''


class StartupVersionTests(unittest.TestCase):
    def test_migration_keeps_unversioned_settings(self):
        migration = re.search(
            r"^    NSInteger lastVersion = .*?(?=^    \[RDAtlantisDefaults\(\) setInteger:)",
            SOURCE.read_text(), re.M | re.S,
        )[0]
        # Check this before running the code. A startup that deletes
        # preferences would delete the real ones (#14).
        for deletion in ("removeItem", "resetStandardUserDefaults", "removePersistentDomain"):
            self.assertNotIn(deletion, migration)

        with tempfile.TemporaryDirectory(prefix="atlantis-version-probe.") as temp:
            source = Path(temp) / "probe.m"
            source.write_text(PROBE.replace("MIGRATION", migration))
            binary = source.with_suffix("")
            subprocess.run(["xcrun", "clang", "-framework", "Foundation", str(source), "-o", str(binary)],
                           check=True)
            lines = subprocess.check_output(
                [binary, Path(temp).resolve() / "preferences"], text=True, env={**os.environ, "CFFIXED_USER_HOME": temp, "HOME": temp},
            ).splitlines()
        # Each version runs with no settings, then with every setting off.
        expected = [
            "YYY", "NNN",  # no version
            "YYY", "NNN",  # 0
            "YYY", "YYY",  # 64
            "-YY", "NYY",  # 70
            "--Y", "NNY",  # 77
            "---", "NNN",  # 106
            "---", "NNN",  # wider than 32 bits
            "---", "NNN",
        ]
        self.assertEqual(lines, expected * 2)


if __name__ == "__main__":
    unittest.main()
