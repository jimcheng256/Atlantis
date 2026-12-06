"""Exercise the production hotkey sheet's callback ownership in AppKit."""

from pathlib import Path
import subprocess
import tempfile
import unittest


HOTKEYS = Path(__file__).resolve().parents[2] / "Support" / "PTHotKeysLib"
PROBE = r'''
#import "PTKeyComboPanel.h"
#import "PTKeyCombo.h"
#import "PTHotKey.h"

@interface Target : NSObject <PTKeyComboPanelDelegate>
@property NSUInteger confirmations;
@end

@implementation Target
- (void)keyComboPanelEnded:(PTKeyComboPanel *)panel {
    self.confirmations++;
}
@end

static void checkParentClose(void) {
    @autoreleasepool {
        NSRect frame = NSMakeRect(0, 0, 200, 100);
        NSWindow *parent = [[NSWindow alloc] initWithContentRect:frame
            styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
        NSWindow *sheet = [[NSWindow alloc] initWithContentRect:frame
            styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
        parent.releasedWhenClosed = NO;
        sheet.releasedWhenClosed = NO;
        PTKeyComboPanel *panel = [[PTKeyComboPanel alloc] initWithWindow:sheet];
        [parent makeKeyAndOrderFront:nil];

        __weak Target *weakTarget;
        __weak PTHotKey *weakHotKey;
        @autoreleasepool {
            Target *target = [[[Target alloc] init] autorelease];
            PTHotKey *hotKey = [[[PTHotKey alloc] init] autorelease];
            [hotKey setName:@"set hotkey"];
            weakTarget = target;
            weakHotKey = hotKey;
            [panel showSheetForHotkey:hotKey forWindow:parent modalDelegate:target];
            [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.3]];
            NSCAssert(sheet.sheetParent == parent, @"Capture window is attached");
            [parent close];
            NSCAssert(target.confirmations == 0, @"Closing cancels the capture");
        }

        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.3]];
        printf("%d %d %d\n", parent.attachedSheet == nil, weakTarget == nil, weakHotKey == nil);
        [panel release];
        [sheet release];
        [parent release];
    }
}

int main(void) {
    [NSApplication sharedApplication];
    dispatch_async(dispatch_get_main_queue(), ^{
        checkParentClose();
        exit(0);
    });
    [NSApp run];
}
'''


class HotkeySheetLifecycleTests(unittest.TestCase):
    def test_parent_close_detaches_sheet_and_releases_callback_context(self):
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory) / "probe.m"
            executable = Path(directory) / "probe"
            source.write_text(PROBE)
            dependencies = ["PTKeyComboPanel", "PTKeyCombo", "PTHotKey", "PTHotKeyCenter", "PTKeyBroadcaster"]
            subprocess.run([
                "xcrun", "clang", "-fobjc-weak", "-framework", "AppKit", "-framework", "Carbon",
                "-I", str(HOTKEYS), str(source),
                *(str(HOTKEYS / f"{name}.m") for name in dependencies),
                "-o", str(executable),
            ], check=True)
            output = subprocess.check_output([executable], text=True, timeout=30)

        self.assertEqual(output.strip(), "1 1 1", "Expected sheet detachment and release of both callback objects")


if __name__ == "__main__":
    unittest.main()
