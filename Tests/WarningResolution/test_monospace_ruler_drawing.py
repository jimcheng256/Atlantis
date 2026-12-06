"""Render the production MUSH editor ruler under light and dark appearances."""

from pathlib import Path
import subprocess
import tempfile
import unittest


RULER = Path(__file__).resolve().parents[2] / "Utility Classes"
PROBE = r'''
#import "RDMonospaceRulerView.h"

@interface DrawingRuler : RDMonospaceRulerView
- (void)configureMarks;
@end

@implementation DrawingRuler
- (void)configureMarks {
    self.frame = NSMakeRect(0, 0, 80, 16);
    _rdIndent = 4.5;
    _rdFontWidth = 8;
}
@end

static void checkAppearance(NSAppearanceName name) {
    [[NSAppearance appearanceNamed:name] performAsCurrentDrawingAppearance:^{
        NSScrollView *scrollView = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, 80, 40)];
        DrawingRuler *ruler = [[DrawingRuler alloc] initWithScrollView:scrollView
            orientation:NSHorizontalRuler];
        [ruler configureMarks];
        // Draw into a 1x bitmap, so pixel coordinates equal points on any
        // display. The samples below assume one pixel per point.
        NSBitmapImageRep *bitmap = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
            pixelsWide:(NSInteger)ruler.bounds.size.width pixelsHigh:(NSInteger)ruler.bounds.size.height
            bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO
            colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
        [NSGraphicsContext saveGraphicsState];
        [NSGraphicsContext setCurrentContext:[NSGraphicsContext graphicsContextWithBitmapImageRep:bitmap]];
        [[NSColor blackColor] setFill];
        NSRectFill(ruler.bounds);
        [ruler drawHashMarksAndLabelsInRect:ruler.bounds];
        [NSGraphicsContext restoreGraphicsState];

        NSColorSpace *space = NSColorSpace.sRGBColorSpace;
        NSColor *background = [[bitmap colorAtX:20 y:8] colorUsingColorSpace:space];
        NSColor *mark = [[bitmap colorAtX:4 y:8] colorUsingColorSpace:space];
        NSCAssert(background && mark && background.alphaComponent > 0.99, @"Opaque background");
        NSCAssert(fabs(background.redComponent - mark.redComponent) > 0.04, @"Visible tick");
        printf("%s %.4f\n", name.UTF8String, background.redComponent);
        [bitmap release];
        [ruler release];
        [scrollView release];
    }];
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        checkAppearance(NSAppearanceNameAqua);
        checkAppearance(NSAppearanceNameDarkAqua);
    }
}
'''


class MonospaceRulerDrawingTests(unittest.TestCase):
    def test_ruler_background_and_ticks_in_light_and_dark_appearances(self):
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory) / "probe.m"
            executable = Path(directory) / "probe"
            source.write_text(PROBE)
            subprocess.run([
                "xcrun", "clang", "-framework", "AppKit", "-I", str(RULER),
                str(source), str(RULER / "RDMonospaceRulerView.m"), "-o", str(executable),
            ], check=True, capture_output=True, text=True)
            output = subprocess.check_output([executable], text=True)

        colors = dict(line.split() for line in output.splitlines())
        self.assertGreater(float(colors["NSAppearanceNameAqua"]), 0.85)
        dark_background = float(colors["NSAppearanceNameDarkAqua"])
        self.assertGreater(dark_background, 0.04)
        self.assertLess(dark_background, 0.35)


if __name__ == "__main__":
    unittest.main()
