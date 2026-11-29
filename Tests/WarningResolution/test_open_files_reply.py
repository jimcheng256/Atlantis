"""Verify one AppKit outcome after every filename has been attempted."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[2] / "Core/RDAtlantisMainController.m"
PROBE = r'''
#import <AppKit/AppKit.h>

@interface ReplyProbe : NSObject
@end
@implementation ReplyProbe
- (void)replyToOpenOrPrint:(NSApplicationDelegateReply)reply {
    puts(reply == NSApplicationDelegateReplySuccess ? "success" : "failure");
}
@end

@interface OpenProbe : NSObject
@end
@implementation OpenProbe
- (BOOL)application:(NSApplication *)app openFile:(NSString *)filename {
    puts(filename.UTF8String);
    return [filename hasPrefix:@"ok"];
}
OPEN_FILES
@end

int main(void) {
    @autoreleasepool {
        OpenProbe *delegate = [OpenProbe new];
        ReplyProbe *app = [ReplyProbe new];
        for (NSArray *files in @[@[@"ok1", @"ok2"], @[@"bad1", @"bad2"],
                                 @[@"bad1", @"ok1", @"bad2", @"ok2"]]) {
            [delegate application:(NSApplication *)app openFiles:files];
        }
        [app release];
        [delegate release];
    }
}
'''


class OpenFilesReplyTests(unittest.TestCase):
    def test_order_and_aggregate_reply(self):
        method = re.search(r"^- \(void\) application:[^\n]* openFiles:[^\n]*\n\{.*?^}",
                           SOURCE.read_text(), re.M | re.S)[0]
        with tempfile.TemporaryDirectory(prefix="atlantis-open-files.") as temp:
            path = Path(temp) / "probe.m"
            path.write_text(PROBE.replace("OPEN_FILES", method))
            binary = path.with_suffix("")
            subprocess.run(
                ["xcrun", "clang", "-framework", "AppKit", str(path), "-o", str(binary)],
                check=True,
            )
            lines = subprocess.check_output([binary], text=True).splitlines()
        self.assertEqual(lines, [
            "ok1", "ok2", "success",
            "bad1", "bad2", "failure",
            "bad1", "ok1", "bad2", "ok2", "failure",
        ])


if __name__ == "__main__":
    unittest.main()
