"""Exercise Keepalive popup saves and restoration at AppKit index widths."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[2] / "Preferences/World/WorldMainEditor.m"

PROBE = r'''
#import <AppKit/AppKit.h>

@interface Probe : NSObject {
@public
    id _rdKeepaliveLogic;
}
@property NSInteger indexOfSelectedItem;
@property(retain) NSNumber *saved;
@property(retain) NSString *character;
@end
@implementation Probe
- (NSInteger)numberOfItems { return 4; }
- (void)selectItemAtIndex:(NSInteger)index { self.indexOfSelectedItem = index; }
- (id)preferences { return self; }
- (void)setPreference:(NSNumber *)value forKey:(NSString *)key withCharacter:(NSString *)character {
    NSCAssert([key isEqual:@"atlantis.network.keepalive"] && !character, @"preference target");
    self.saved = value;
}
- (void)removePreferenceForKey:(NSString *)key withCharacter:(NSString *)character {
    NSCAssert([key isEqual:@"atlantis.network.keepalive"] && [character isEqual:@"test character"], @"removal target");
    printf("removed the character's copy\n");
}
- (id)preferenceForKey:(NSString *)key withCharacter:(id)character fallback:(BOOL)fallback {
    NSCAssert(!character && fallback == (self.character != nil), @"the world's setting");
    return self.saved;
}
CHANGE
- (void)commit {
    COMMIT
}
- (void)restore {
    NSNumber *numResult;
    RESTORE
}
@end

int main(void) {
    @autoreleasepool {
        Probe *probe = [Probe new];
        probe->_rdKeepaliveLogic = probe;
        for (NSNumber *input in @[@0, @1, @2, @3, @(-1), @4, @4294967297LL]) {
            probe.saved = @2;
            probe.indexOfSelectedItem = input.integerValue;
            [probe keepaliveChanged:probe];
            printf("change %ld\n", (long)probe.saved.integerValue);
            probe.saved = @2;
            probe.indexOfSelectedItem = input.integerValue;
            [probe commit];
            printf("commit %ld\n", (long)probe.saved.integerValue);
            probe.saved = input;
            [probe restore];
            printf("restore %ld\n", (long)probe.indexOfSelectedItem);
        }
        probe.saved = nil;
        [probe restore];
        printf("default %ld\n", (long)probe.indexOfSelectedItem);
        // #76: a character shows its world's setting and never saves one.
        probe.character = @"test character";
        probe.saved = @2;
        [probe restore];
        printf("character shows %ld\n", (long)probe.indexOfSelectedItem);
        probe.indexOfSelectedItem = 3;
        [probe commit];
        printf("world keeps %ld\n", (long)probe.saved.integerValue);
        probe.character = nil;
        [probe release];
    }
}
'''


class WorldKeepaliveSelectionTests(unittest.TestCase):
    def test_selection_and_legacy_preferences(self):
        source = SOURCE.read_text()
        change = re.search(r"^- \(void\) keepaliveChanged:.*?^}", source, re.M | re.S)[0]
        final_commit = re.search(r"^- \(void\) finalCommit.*?^}", source, re.M | re.S)[0]
        commit = re.search(
            r'removePreferenceForKey:@"atlantis.world.ssl".*?^    }\n(.*?)'
            r'^    result = \[_rdCharacterName stringValue\];',
            final_commit, re.M | re.S,
        )[1]
        # The keepalive code ends where the next setting is loaded.
        restore = re.search(
            r'^    numResult = [^\n]*atlantis.network.keepalive.*?'
            r'(?=^    (?:numResult|result) = )',
            source, re.M | re.S,
        )[0]
        probe = PROBE.replace("CHANGE", change).replace("COMMIT", commit).replace("RESTORE", restore)
        with tempfile.TemporaryDirectory(prefix="atlantis-keepalive.") as temp:
            path = Path(temp) / "probe.m"
            path.write_text(probe)
            binary = path.with_suffix("")
            subprocess.run(
                ["xcrun", "clang", "-framework", "AppKit", str(path), "-o", str(binary)],
                check=True,
            )
            observed = subprocess.check_output([binary], text=True).splitlines()
        expected = []
        for index in range(4):
            expected.extend([f"change {index}", f"commit {index}", f"restore {index}"])
        expected.extend(["change 2", "commit 2", "restore 0"] * 3)
        self.assertEqual(observed, expected + [
            "default 0", "character shows 2", "removed the character's copy", "world keeps 2",
        ])


if __name__ == "__main__":
    unittest.main()
