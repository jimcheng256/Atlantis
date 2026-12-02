"""Verify the main toolbar's effective defaults with AppKit."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[2] / "Core/RDAtlantisMainController.m"
PROBE = r'''
#import <AppKit/AppKit.h>

@interface Probe : NSObject <NSToolbarDelegate>
@end

@implementation Probe
DEFAULT_ITEMS

- (NSArray *)toolbarAllowedItemIdentifiers:(NSToolbar *)toolbar {
    return [self toolbarDefaultItemIdentifiers:toolbar];
}

- (NSToolbarItem *)toolbar:(NSToolbar *)toolbar
    itemForItemIdentifier:(NSString *)identifier
    willBeInsertedIntoToolbar:(BOOL)inserted
{
    if (![@[@"addressBook", @"worldConnection", @"spawnSearch"] containsObject:identifier]) {
        return nil;
    }
    NSToolbarItem *item = [[[NSToolbarItem alloc] initWithItemIdentifier:identifier] autorelease];
    item.label = identifier;
    item.image = [NSImage imageNamed:NSImageNameAddTemplate];
    return item;
}
@end

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 600, 300)
            styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
        Probe *delegate = [[Probe alloc] init];
        NSToolbar *toolbar = [[NSToolbar alloc] initWithIdentifier:NSUUID.UUID.UUIDString];
        toolbar.delegate = delegate;
        window.toolbar = toolbar;
        toolbar.visible = YES;
        [window makeKeyAndOrderFront:nil];
        [window displayIfNeeded];
        for (NSToolbarItem *item in toolbar.items) {
            puts(item.itemIdentifier.UTF8String);
        }
        window.toolbar = nil;
        [toolbar release];
        [delegate release];
        [window release];
    }
}
'''


class MainToolbarItemsTests(unittest.TestCase):
    def test_appkit_installs_main_toolbar_defaults_in_order(self):
        source = SOURCE.read_text()
        method = re.search(r"^- \(NSArray \*\) toolbarDefaultItemIdentifiers:.*?^}", source, re.M | re.S)[0]
        with tempfile.TemporaryDirectory(prefix="atlantis-main-toolbar.") as temp:
            path = Path(temp) / "probe.m"
            path.write_text(PROBE.replace("DEFAULT_ITEMS", method))
            binary = path.with_suffix("")
            subprocess.run(
                ["xcrun", "clang", "-Wno-deprecated-declarations", "-framework", "AppKit",
                 str(path), "-o", str(binary)],
                check=True,
            )
            items = subprocess.check_output([binary], text=True).splitlines()
        self.assertEqual(items, ["addressBook", "worldConnection", "NSToolbarFlexibleSpaceItem", "spawnSearch"])
