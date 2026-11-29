"""Verify native-width MUSH palette indexes, AppKit tags, and export defaults."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[2] / "Misc/MUSHTextEditor.m"
PROBE = r'''
#import <AppKit/AppKit.h>

static const NSUInteger wideIndex = (1ULL << 32) + 1;
static NSUserDefaults *RDAtlantisDefaults(void) { return nil; }

@interface Palette : NSObject
@end
@implementation Palette
- (NSUInteger)indexOfObject:(NSColor *)color {
    if ([color isEqual:[NSColor redColor]])
        return 1;
    if ([color isEqual:[NSColor whiteColor]])
        return 7;
    if ([color isEqual:[NSColor orangeColor]])
        return wideIndex;
    return NSNotFound;
}
- (NSColor *)objectAtIndex:(NSUInteger)index {
    if (index == wideIndex)
        return [NSColor orangeColor];
    if (index == 1)
        return [NSColor redColor];
    return nil;
}
- (id)preferenceForKey:(NSString *)key { return self; }
@end

@interface RDAtlantisMainController : NSObject
+ (instancetype)controller;
- (instancetype)globalWorld;
- (id)preferenceForKey:(NSString *)key withCharacter:(NSString *)character;
@end
@implementation RDAtlantisMainController
+ (instancetype)controller { return nil; }
- (instancetype)globalWorld { return nil; }
- (id)preferenceForKey:(NSString *)key withCharacter:(NSString *)character { return nil; }
@end

@interface Probe : NSObject {
@public
    Palette *_rdWorld;
    id _rdAnsiTypePicker, _rdEditorView;
    BOOL _rdIsBackground;
    NSAttributedString *_storage;
    NSInteger _tag;
}
@end

@implementation Probe
- (id)textStorage { return _storage; }
- (id)selectedCell { return self; }
- (NSInteger)tag { return _tag; }
PALETTE_LOOKUP
PALETTE_COLOR
PICK_COLOR_ID
{
    printf("picked %ld %d\n", (long)colorId, isBG);
}
PICK_COLOR
EXPORT_HELPERS
EXPORT
@end

int main(void) {
    @autoreleasepool {
        Probe *probe = [Probe new];
        probe->_rdWorld = [Palette new];
        probe->_rdAnsiTypePicker = probe;
        probe->_rdEditorView = probe;

        NSMutableAttributedString *text = [[NSMutableAttributedString alloc] initWithString:@"AB"
            attributes:@{NSForegroundColorAttributeName: [NSColor redColor]}];
        probe->_storage = text;
        printf("ordinary export %s\n", [probe editorAsMUSHText].UTF8String);
        printf("ordinary lookup %d %ld\n", [[probe colorForId:1] isEqual:[NSColor redColor]],
               (long)[probe idForColor:[NSColor redColor]]);
        probe->_tag = 1;
        [probe colorPicked:probe];

        [text setAttributes:@{NSForegroundColorAttributeName: [NSColor blueColor]}
                      range:NSMakeRange(0, 1)];
        [text setAttributes:@{NSForegroundColorAttributeName: [NSColor whiteColor]}
                      range:NSMakeRange(1, 1)];
        probe->_tag = 0;
        printf("missing color export %s\n", [probe editorAsMUSHText].UTF8String);

        printf("wide lookup %d %ld\n", [[probe colorForId:wideIndex] isEqual:[NSColor orangeColor]],
               (long)[probe idForColor:[NSColor orangeColor]]);
        probe->_tag = wideIndex;
        probe->_rdIsBackground = YES;
        [probe colorPicked:probe];
        printf("missing index %d\n", [probe idForColor:[NSColor blueColor]] == NSNotFound);

        [text release];
        [probe->_rdWorld release];
        [probe release];
    }
}
'''


class MUSHPaletteIndexTests(unittest.TestCase):
    def test_palette_tags_missing_color_and_exact_export(self):
        source = SOURCE.read_text()
        patterns = {
            "PALETTE_LOOKUP": r"^- \((?:int|NSInteger)\) idForColor:.*?^}",
            "PALETTE_COLOR": r"^- \(NSColor \*\) colorForId:[^;\n]+\n\{.*?^}",
            "PICK_COLOR_ID": r"^- \(void\) colorPickedId:[^;\n]+$",
            "PICK_COLOR": r"^- \(void\) colorPicked:.*?^}",
            "EXPORT_HELPERS": r"^- \(BOOL\) isUnderlinedInAttributes:.*?(?=^- \(NSString \*\) editorAsMUSHText\n)",
            "EXPORT": r"^- \(NSString \*\) editorAsMUSHText\n\{.*?^}",
        }
        probe = PROBE
        for name, pattern in patterns.items():
            probe = re.sub(rf"^{name}$", lambda _: re.search(pattern, source, re.M | re.S)[0], probe, flags=re.M)
        with tempfile.TemporaryDirectory(prefix="atlantis-mush-palette.") as temp:
            path = Path(temp) / "probe.m"
            path.write_text(probe)
            binary = path.with_suffix("")
            subprocess.run(
                ["xcrun", "clang", "-framework", "AppKit", str(path), "-o", str(binary)],
                check=True,
            )
            lines = subprocess.check_output([binary]).splitlines()
        self.assertEqual(lines, [
            b"ordinary export %cn%crAB%cn",
            b"ordinary lookup 1 1",
            b"picked 1 0",
            b"missing color export %cnAB%cn",
            b"wide lookup 1 4294967297",
            b"picked 4294967297 1",
            b"missing index 1",
        ])


if __name__ == "__main__":
    unittest.main()
