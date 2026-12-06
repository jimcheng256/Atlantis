"""Verify AppKit measures the production custom toolbar view setup."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


TOOLBAR = Path(__file__).resolve().parents[2] / "Toolbar System"
PROBE = r'''
#import <AppKit/AppKit.h>

@interface Controller : NSObject
@property(nonatomic, retain) NSView *contentView;
@end
@implementation Controller
@end

static void configureSearch(NSToolbarItem *item, Controller *controller) {
SEARCH_SETUP
}

static void configureStatus(NSToolbarItem *item, Controller *controller) {
STATUS_SETUP
}

@interface Delegate : NSObject <NSToolbarDelegate>
@property BOOL useLegacySizing;
@end

@implementation Delegate
- (NSArray *)toolbarAllowedItemIdentifiers:(NSToolbar *)toolbar {
    return @[@"search", @"status"];
}
- (NSArray *)toolbarDefaultItemIdentifiers:(NSToolbar *)toolbar {
    return [self toolbarAllowedItemIdentifiers:toolbar];
}
- (NSToolbarItem *)toolbar:(NSToolbar *)toolbar
    itemForItemIdentifier:(NSString *)identifier
    willBeInsertedIntoToolbar:(BOOL)inserted
{
    NSToolbarItem *item = [[[NSToolbarItem alloc] initWithItemIdentifier:identifier] autorelease];
    Controller *controller = [[[Controller alloc] init] autorelease];
    BOOL search = [identifier isEqualToString:@"search"];
    NSSize nibSize = search ? NSMakeSize(139, 41) : NSMakeSize(140, 43);
    controller.contentView = [[[NSView alloc] initWithFrame:(NSRect){NSZeroPoint, nibSize}] autorelease];
    if (self.useLegacySizing) {
        item.view = controller.contentView;
        item.minSize = nibSize;
        item.maxSize = nibSize;
    } else if (search) {
        configureSearch(item, controller);
    } else {
        configureStatus(item, controller);
    }
    return item;
}
@end

static void measureToolbar(BOOL legacy, NSToolbarDisplayMode displayMode) {
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 850, 420)
        styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    Delegate *delegate = [[Delegate alloc] init];
    delegate.useLegacySizing = legacy;
    NSToolbar *toolbar = [[NSToolbar alloc] initWithIdentifier:NSUUID.UUID.UUIDString];
    toolbar.delegate = delegate;
    toolbar.displayMode = displayMode;
    window.toolbar = toolbar;
    toolbar.visible = YES;
    [window makeKeyAndOrderFront:nil];
    for (NSNumber *width in @[@850, @550]) {
        [window setContentSize:NSMakeSize(width.doubleValue, 420)];
        [window displayIfNeeded];
        for (NSToolbarItem *item in toolbar.items) {
            NSSize size = item.view.frame.size;
            printf("%s %.0f %.0f %d\n", item.itemIdentifier.UTF8String,
                size.width, size.height, item.view.window == window);
        }
    }
    window.toolbar = nil;
    [toolbar release];
    [delegate release];
    [window release];
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        measureToolbar(YES, NSToolbarDisplayModeIconAndLabel);
        measureToolbar(YES, NSToolbarDisplayModeIconOnly);
        measureToolbar(NO, NSToolbarDisplayModeIconAndLabel);
        measureToolbar(NO, NSToolbarDisplayModeIconOnly);
    }
}

'''


class ToolbarViewSizingTests(unittest.TestCase):
    def test_search_and_status_keep_their_fixed_sizes_on_window_resize(self):
        probe = PROBE
        for marker, name in [("SEARCH_SETUP", "ToolbarSearch"), ("STATUS_SETUP", "ToolbarWorldStatus")]:
            source = (TOOLBAR / f"{name}.m").read_text()
            setup = re.search(
                r'\[item setPaletteLabel:[^\n]+\n(.*?)(?:\n    }|\n        objc_setAssociatedObject|\n        \[controller release\])',
                source, re.S,
            )[1]
            probe = probe.replace(marker, setup.rstrip())
        with tempfile.TemporaryDirectory(prefix="atlantis-toolbar-sizing.") as temp:
            source = Path(temp) / "probe.m"
            source.write_text(probe)
            executable = source.with_suffix("")
            subprocess.run(
                ["xcrun", "clang", "-Wno-deprecated-declarations", "-framework", "AppKit",
                 str(source), "-o", str(executable)],
                check=True,
            )
            sizes = subprocess.check_output([executable], text=True).splitlines()
        self.assertEqual(len(sizes), 16)
        legacy, production = sizes[:8], sizes[8:]
        self.assertEqual(production, legacy)
        for line, identifier, width in zip(production, ["search", "status"] * 4, [139, 140] * 4):
            actual_id, actual_width, height, attached = line.split()
            self.assertEqual((actual_id, int(actual_width), attached), (identifier, width, "1"))
            self.assertGreater(int(height), 0)
