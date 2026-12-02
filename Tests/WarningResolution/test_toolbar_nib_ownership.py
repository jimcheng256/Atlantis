"""Verify the toolbar controllers own their nib views until teardown."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


TOOLBAR = Path(__file__).resolve().parents[2] / "Toolbar System"
PROBE = r'''
#import <AppKit/AppKit.h>

static NSUInteger releasedViews;
@interface ProbeView : NSView
@end
@implementation ProbeView
- (void)dealloc {
    releasedViews++;
    [super dealloc];
}
@end

@interface RDTextField : NSSearchField
@property BOOL requireEnterCommit;
@end
@implementation RDTextField
@end

@interface ProbeBundle : NSObject
+ (BOOL)loadNibNamed:(NSString *)name owner:(id)owner;
+ (instancetype)mainBundle;
- (BOOL)loadNibNamed:(NSString *)name owner:(id)owner topLevelObjects:(NSArray **)objects;
@end

@interface ToolbarSearchController : NSObject <NSSearchFieldDelegate> {
@public
    NSView *_rdSearchView;
    RDTextField *_rdSearchField;
}
- (NSView *)contentView;
@end

@interface ToolbarWorldStatusController : NSObject {
@public
    NSView *_rdStatusView;
    NSButton *_rdSSLButton, *_rdMCCPButton, *_rdMCPButton;
}
- (NSView *)contentView;
@end

@implementation ProbeBundle
+ (instancetype)mainBundle { return [[[self alloc] init] autorelease]; }

+ (ProbeView *)newViewForNib:(NSString *)name owner:(id)owner {
    ProbeView *view = [[ProbeView alloc] initWithFrame:NSMakeRect(0, 0, 140, 43)];
    if ([name isEqualToString:@"ToolbarSearch"]) {
        ToolbarSearchController *search = owner;
        search->_rdSearchView = view;
        search->_rdSearchField = [[[RDTextField alloc] initWithFrame:NSZeroRect] autorelease];
        [view addSubview:search->_rdSearchField];
    } else {
        NSCAssert([name isEqualToString:@"ToolbarStatus"], @"Expected the status nib");
        ((ToolbarWorldStatusController *)owner)->_rdStatusView = view;
    }
    return view;
}

+ (BOOL)loadNibNamed:(NSString *)name owner:(id)owner {
    [self newViewForNib:name owner:owner];
    return YES;
}

- (BOOL)loadNibNamed:(NSString *)name owner:(id)owner topLevelObjects:(NSArray **)objects {
    ProbeView *view = [[[self class] newViewForNib:name owner:owner] autorelease];
    if (objects) *objects = @[view];
    return YES;
}
@end

#define NSBundle ProbeBundle
static NSMenu *g_searchMenu;
@implementation ToolbarSearchController
SEARCH_METHODS
@end
@implementation ToolbarWorldStatusController
STATUS_METHODS
@end

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        ToolbarSearchController *search;
        ToolbarWorldStatusController *status;
        @autoreleasepool {
            search = [[ToolbarSearchController alloc] init];
            status = [[ToolbarWorldStatusController alloc] init];
        }
        @autoreleasepool {
            NSCAssert(releasedViews == 0, @"The views must survive the nib load pool");
            NSCAssert([search contentView] && [status contentView], @"The view outlets must be connected");
            NSCAssert(search->_rdSearchField.delegate == search, @"Search delegate");
            NSCAssert(search->_rdSearchField.requireEnterCommit, @"Return handling");
            [search release];
            [status release];
        }
        NSCAssert(releasedViews == 2, @"Both views must release with their controllers");
    }
}
'''


class ToolbarNibOwnershipTests(unittest.TestCase):
    def test_top_level_views_live_as_long_as_their_controllers(self):
        probe = PROBE
        for marker, controller in [
            ("SEARCH_METHODS", "ToolbarSearchController"),
            ("STATUS_METHODS", "ToolbarWorldStatusController"),
        ]:
            source = (TOOLBAR / f"{controller}.m").read_text()
            methods = re.findall(r"^- \((?:id|void|NSView \*)\) (?:init|dealloc|contentView)\n\{.*?^}", source, re.M | re.S)
            self.assertEqual(len(methods), 3)
            probe = probe.replace(marker, "\n".join(methods))
        with tempfile.TemporaryDirectory(prefix="atlantis-toolbar-nib.") as temp:
            source = Path(temp) / "probe.m"
            source.write_text(probe)
            executable = source.with_suffix("")
            subprocess.run(["xcrun", "clang", "-framework", "AppKit", str(source), "-o", str(executable)], check=True)
            subprocess.run([executable], check=True)
