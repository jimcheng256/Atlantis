"""Compare the HTML log and script bridge CSS color output."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]
SOURCES = ("Log System/RDHTMLLog.m", "Scripting/ScriptBridge.m")


class HTMLColorSpaceTests(unittest.TestCase):
    def test_css_colors_preserve_legacy_hex(self):
        implementations = []
        for index, name in enumerate(SOURCES):
            source = (ROOT / name).read_text()
            method = re.search(
                r"^- \(NSString \*\) webCode:\(NSColor \*\)color\n\{.*?^}",
                source, re.M | re.S,
            )[0]
            implementations.append(
                f"@interface ColorProbe{index} : NSObject\n"
                f"- (NSString *)webCode:(NSColor *)color;\n@end\n"
                f"@implementation ColorProbe{index}\n{method}\n@end"
            )

        probe = r'''
#import <AppKit/AppKit.h>

PRODUCTION_METHODS

static NSString *legacyHex(NSColor *color) {
    NSColor *rgb = [color colorUsingColorSpaceName:NSDeviceRGBColorSpace];
    return [NSString stringWithFormat:@"#%02X%02X%02X",
            (int)(rgb.redComponent * 255.0), (int)(rgb.greenComponent * 255.0),
            (int)(rgb.blueComponent * 255.0)];
}

int main(void) {
    @autoreleasepool {
        ColorProbe0 *logger = [ColorProbe0 new];
        ColorProbe1 *script = [ColorProbe1 new];
        NSColor *device = [NSColor colorWithDeviceRed:0.25 green:0.5 blue:0.75 alpha:0.5];
        NSColor *pattern = [NSColor colorWithPatternImage:[[NSImage alloc] initWithSize:NSMakeSize(2, 2)]];
        NSArray<NSColor *> *colors = @[
            NSColor.blackColor, NSColor.whiteColor, NSColor.textBackgroundColor, device, pattern,
            [NSColor colorWithCalibratedRed:0.125 green:0.375 blue:0.75 alpha:0.5],
            [NSColor colorWithSRGBRed:0.8 green:0.3 blue:0.1 alpha:1],
            [NSColor colorWithDisplayP3Red:0.2 green:0.9 blue:0.5 alpha:1],
            [NSColor colorWithCalibratedWhite:0.4 alpha:0.7],
            [NSColor colorWithDeviceCyan:0.4 magenta:0.2 yellow:0.9 black:0.1 alpha:1],
        ];
        NSCAssert([[logger webCode:device] isEqualToString:@"#3F7FBF"], @"Device RGB rounding");
        NSCAssert([[script webCode:nil] isEqualToString:@"#000000"], @"Missing color fallback");
        for (NSAppearanceName name in @[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]) {
            [[NSAppearance appearanceNamed:name] performAsCurrentDrawingAppearance:^{
                for (NSColor *color in colors) {
                    NSString *expected = legacyHex(color);
                    NSCAssert([[logger webCode:color] isEqualToString:expected], @"Log color: %@", color);
                    NSCAssert([[script webCode:color] isEqualToString:expected], @"Script color: %@", color);
                }
            }];
        }
    }
    return 0;
}
'''.replace("PRODUCTION_METHODS", "\n".join(implementations))
        with tempfile.TemporaryDirectory(prefix="atlantis-html-color-space-") as directory:
            path = Path(directory) / "probe.m"
            path.write_text(probe)
            executable = path.with_suffix("")
            subprocess.run(
                ["xcrun", "clang", "-fobjc-arc", "-Wno-deprecated-declarations",
                 "-framework", "AppKit", str(path), "-o", str(executable)],
                check=True,
            )
            subprocess.run([str(executable)], check=True)
