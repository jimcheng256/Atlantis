"""Compare cursor tint components after legacy and current RGB conversion."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]
VIEWS = ("RDAtlantisTextInputView.m", "RDMUSHTextView.m")


class CursorColorSpaceTests(unittest.TestCase):
    def test_cursor_tint_preserves_legacy_components(self):
        functions = []
        for index, name in enumerate(VIEWS):
            source = (ROOT / "Misc" / name).read_text()
            body = re.search(
                r"NSColor \*tempBackground = .*?NSColor \*tempColor = .*?;",
                source, re.S,
            )[0]
            body = body.replace("[self backgroundColor]", "background")
            functions.append(
                f"static NSColor *tint{index}(NSColor *background) {{\n"
                f"{body}\nreturn tempColor;\n}}"
            )

        probe = r'''
#import <AppKit/AppKit.h>

PRODUCTION_TINTS

static NSColor *legacyTint(NSColor *background) {
    NSColor *rgb = [background colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
    return [NSColor colorWithCalibratedRed:1.0 - (float)rgb.redComponent
                                    green:1.0 - (float)rgb.blueComponent
                                     blue:1.0 - (float)rgb.greenComponent
                                    alpha:1.0];
}

int main(void) {
    @autoreleasepool {
        NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(2, 2)];
        NSArray<NSColor *> *colors = @[
            NSColor.blackColor, NSColor.whiteColor, NSColor.textBackgroundColor,
            [NSColor colorWithCalibratedRed:0.125 green:0.375 blue:0.75 alpha:0.5],
            [NSColor colorWithSRGBRed:0.8 green:0.3 blue:0.1 alpha:1],
            [NSColor colorWithDisplayP3Red:0.2 green:0.9 blue:0.5 alpha:1],
            [NSColor colorWithCalibratedWhite:0.4 alpha:0.7],
            [NSColor colorWithDeviceRed:0.3 green:0.6 blue:0.9 alpha:1],
            [NSColor colorWithDeviceCyan:0.4 magenta:0.2 yellow:0.9 black:0.1 alpha:1],
            [NSColor colorWithPatternImage:image],
        ];
        for (NSAppearanceName name in @[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]) {
            [[NSAppearance appearanceNamed:name] performAsCurrentDrawingAppearance:^{
                for (NSColor *background in colors) {
                    NSColor *expected = legacyTint(background);
                    NSCAssert([tint0(background) isEqual:expected], @"Input tint: %@", background);
                    NSCAssert([tint1(background) isEqual:expected], @"MUSH tint: %@", background);
                }
            }];
        }
    }
    return 0;
}
'''.replace("PRODUCTION_TINTS", "\n".join(functions))
        with tempfile.TemporaryDirectory(prefix="atlantis-cursor-color-space-") as directory:
            path = Path(directory) / "probe.m"
            path.write_text(probe)
            executable = path.with_suffix("")
            subprocess.run(
                ["xcrun", "clang", "-Wno-deprecated-declarations", "-framework", "AppKit",
                 str(path), "-o", str(executable)],
                check=True,
            )
            subprocess.run([str(executable)], check=True)
