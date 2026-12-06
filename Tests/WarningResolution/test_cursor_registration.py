"""Check that both cursor recoloring methods install the custom I-beam."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]
VIEWS = ("RDAtlantisTextInputView", "RDMUSHTextView")


class CursorRegistrationTests(unittest.TestCase):
    def test_custom_cursor_is_installed_and_reused(self):
        implementations = []
        for name in VIEWS:
            source = (ROOT / "Misc" / f"{name}.m").read_text()
            method = re.search(r"^- \(void\)recolorCursor\n\{.*?^}", source, re.M | re.S)[0]
            implementations.append(f"""
@interface {name} : CursorProbe {{
    NSCursor *_rdBaseCursor;
}}
@end
@implementation {name}
{method}
- (void)dealloc {{
    [_rdBaseCursor release];
    [super dealloc];
}}
@end
""")

        probe = r'''
#import <AppKit/AppKit.h>

@interface CursorProbe : NSTextView
@property (retain) NSCursor *registeredCursor;
@property NSRect registeredRect;
- (void)recolorCursor;
@end
@implementation CursorProbe
- (void)addCursorRect:(NSRect)rect cursor:(NSCursor *)cursor {
    self.registeredRect = rect;
    self.registeredCursor = cursor;
    [super addCursorRect:rect cursor:cursor];
}
- (void)recolorCursor {}
- (void)dealloc {
    [_registeredCursor release];
    [super dealloc];
}
@end

PRODUCTION_METHODS

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        for (Class viewClass in @[RDAtlantisTextInputView.class, RDMUSHTextView.class]) {
            NSRect frame = NSMakeRect(0, 0, 200, 80);
            NSScrollView *scrollView = [[[NSScrollView alloc] initWithFrame:frame] autorelease];
            CursorProbe *view = [[[viewClass alloc] initWithFrame:frame] autorelease];
            scrollView.documentView = view;
            [view recolorCursor];
            NSCursor *cursor = view.registeredCursor;
            NSCAssert(cursor && cursor != NSCursor.IBeamCursor, @"Expected a custom I-beam");
            NSCAssert(scrollView.documentCursor == cursor, @"Scroll view did not receive the cursor");
            NSCAssert(NSEqualRects(view.registeredRect, view.visibleRect), @"Wrong cursor rect");
            NSCAssert(NSEqualSizes(cursor.image.size, NSCursor.IBeamCursor.image.size), @"Wrong image size");
            NSCAssert(NSEqualPoints(cursor.hotSpot, NSCursor.IBeamCursor.hotSpot), @"Wrong hotspot");
            [view recolorCursor];
            NSCAssert(view.registeredCursor == cursor, @"The cached cursor was not reused");
        }
    }
    return 0;
}
'''.replace("PRODUCTION_METHODS", "\n".join(implementations))
        with tempfile.TemporaryDirectory(prefix="atlantis-cursor-registration-") as directory:
            path = Path(directory) / "probe.m"
            path.write_text(probe)
            executable = path.with_suffix("")
            subprocess.run(
                ["xcrun", "clang", "-Wno-deprecated-declarations", "-framework", "AppKit",
                 str(path), "-o", str(executable)],
                check=True,
            )
            subprocess.run([str(executable)], check=True)
