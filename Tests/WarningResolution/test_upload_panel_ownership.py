"""Check the upload action's ownership handoff for both open results."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest

SOURCE = Path(__file__).resolve().parents[2] / "Event System/Actions/Action-UploadpanelOpen.m"
PROBE = r'''
#import <Foundation/Foundation.h>
@class AtlantisState;

static BOOL shouldOpen;
static NSUInteger released;

@interface UploadPanel : NSObject
- (instancetype)initWithState:(AtlantisState *)state;
- (BOOL)openPanel;
@end
@implementation UploadPanel
- (instancetype)initWithState:(AtlantisState *)state { return [super init]; }
- (BOOL)openPanel { return shouldOpen; }
- (void)dealloc {
    released++;
    [super dealloc];
}
@end

@interface Action : NSObject
@end
@implementation Action
EXECUTE
@end

int main(void) {
    @autoreleasepool {
        Action *action = [[Action alloc] init];
        BOOL failed = [action executeForState:nil];
        shouldOpen = YES;
        BOOL opened = [action executeForState:nil];
        [action release];
        printf("%d %d %lu\n", failed, opened, (unsigned long)released);
    }
}
'''


class UploadPanelOwnershipTests(unittest.TestCase):
    def test_action_releases_its_initial_panel_reference(self):
        action = re.search(r"^- \(BOOL\) executeForState:.*?^}", SOURCE.read_text(), re.M | re.S)[0]
        with tempfile.TemporaryDirectory(prefix="atlantis-upload-panel.") as temporary:
            source = Path(temporary) / "probe.m"
            source.write_text(PROBE.replace("EXECUTE", action))
            executable = source.with_suffix("")
            subprocess.run(["xcrun", "clang", "-framework", "Foundation", str(source),
                            "-o", str(executable)], check=True)
            self.assertEqual(subprocess.check_output([executable], text=True), "0 1 2\n")
