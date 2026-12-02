"""Check the spawn divider against Lemuria's actual background setter."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]
LEMURIA = ROOT.parent / "Lemuria" / "Nested View System"
PROBE = r'''
#import <AppKit/AppKit.h>
@interface RBSplitView : NSObject {
    NSImage *dividerBg;
    NSImage *divider;
}
- (NSImage *)divider;
- (void)setDivider:(NSImage *)image;
@property(nonatomic) CGFloat dividerThickness;
- (void)setDividerBackground:(NSImage *)image;
- (NSImage *)dividerBackground;
@end
@implementation RBSplitView
- (BOOL)couplingSplitView { return NO; }
- (void)setMustAdjust {}
LEMURIA_SETTER
LEMURIA_DIMPLE_SETTER
- (NSImage *)divider { return divider; }
- (NSImage *)dividerBackground { return dividerBg; }
- (void)dealloc {
    [divider release];
    [dividerBg release];
    [super dealloc];
}
@end

ATLANTIS_SETUP

int main(int argc, char **argv) {
    @autoreleasepool {
        NSImage *original = [[NSImage alloc] initWithContentsOfFile:@(argv[1])];
        NSImage *background = [original copy];
        NSImage *dimple = [[NSImage alloc] initWithContentsOfFile:@(argv[2])];
        RBSplitView *split = [RBSplitView new];
        RDSpawnConfigureDivider(split, dimple, background);
        NSImage *installed = [split dividerBackground];
        NSCAssert(installed && [installed isFlipped], @"The divider draws using the flipped background");
        NSCAssert(![original isFlipped], @"The shared asset stays unmodified");
        NSCAssert([[installed TIFFRepresentation] isEqual:[original TIFFRepresentation]], @"Same image bytes");
        NSCAssert([[split.divider TIFFRepresentation] isEqual:[dimple TIFFRepresentation]], @"Same dimple");
        NSCAssert(split.dividerThickness == 8, @"Same thickness");
        RDSpawnConfigureDivider(split, nil, nil);
        NSCAssert(!split.divider && ![split dividerBackground] && split.dividerThickness == 8, @"Missing assets");
        [split release];
        [dimple release];
        [background release];
        [original release];
    }
}
'''


class SpawnDividerImageTests(unittest.TestCase):
    def test_lemuria_installs_the_same_divider_assets(self):
        lemuria = (LEMURIA / "RBSplitView.m").read_text()
        setter = re.search(
            r"^- \(void\)setDividerBackground:.*?^}",
            lemuria, re.M | re.S,
        )[0]
        dimple_setter = re.search(r"^- \(void\)setDivider:.*?^}", lemuria, re.M | re.S)[0]
        setup = re.search(
            r"^void RDSpawnConfigureDivider\(.*?^}",
            (ROOT / "Worlds/Spawn/RDAtlantisSpawnInterop.m").read_text(), re.M | re.S,
        )[0]
        with tempfile.TemporaryDirectory(prefix="atlantis-spawn-divider.") as temp:
            source = Path(temp) / "probe.m"
            source.write_text(
                PROBE.replace("LEMURIA_SETTER", setter)
                .replace("LEMURIA_DIMPLE_SETTER", dimple_setter)
                .replace("ATLANTIS_SETUP", setup)
            )
            binary = source.with_suffix("")
            subprocess.run(
                ["xcrun", "clang", "-Wno-deprecated-declarations", "-framework", "AppKit",
                 str(source), "-o", str(binary)],
                check=True,
            )
            subprocess.run(
                [binary, ROOT / "Worlds/spawn-splitter.tiff", ROOT / "Worlds/spawn-dimple.tiff"],
                check=True,
            )
