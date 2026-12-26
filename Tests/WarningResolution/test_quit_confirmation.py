"""Check that quitting with connected worlds requires explicit confirmation."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[2] / "Core/RDAtlantisMainController.m"

PROBE = r'''
#import <AppKit/AppKit.h>

static NSModalResponse response;
static NSString *cancelKey;
static int modalRuns;

@interface FakeAlert : NSObject
@property BOOL legacy;
@property(copy) NSString *messageText;
@property(copy) NSString *informativeText;
@property(retain) NSMutableArray *buttonTitles;
+ (instancetype)alertWithMessageText:(id)title defaultButton:(id)accept
                    alternateButton:(id)cancel otherButton:(id)other
          informativeTextWithFormat:(id)message;
@end
@implementation FakeAlert
- (instancetype)init {
    self = [super init];
    if (self) self.buttonTitles = [NSMutableArray array];
    return self;
}
+ (instancetype)alertWithMessageText:(id)title defaultButton:(id)accept
                    alternateButton:(id)cancel otherButton:(id)other
          informativeTextWithFormat:(id)message {
    FakeAlert *alert = [[[self alloc] init] autorelease];
    alert.legacy = YES;
    alert.messageText = title;
    alert.informativeText = message;
    [alert addButtonWithTitle:accept];
    [alert addButtonWithTitle:cancel];
    return alert;
}
- (NSButton *)addButtonWithTitle:(NSString *)title {
    [self.buttonTitles addObject:title];
    return (NSButton *)self;
}
- (NSArray *)buttons { return @[self, self]; }
- (void)setKeyEquivalent:(NSString *)key { cancelKey = key; }
- (NSModalResponse)runModal {
    NSCAssert([self.messageText isEqual:@"Really Quit?"], @"Original title");
    NSCAssert([self.informativeText isEqual:@"There are still connected worlds.  Are you sure you want to quit?"], @"Original message");
    NSArray *expectedButtons = @[@"Quit", @"Don't Quit"];
    NSCAssert([self.buttonTitles isEqual:expectedButtons], @"Button order");
    modalRuns++;
    if (response == NSAlertFirstButtonReturn && self.legacy) return NSAlertDefaultReturn;
    if (response == NSAlertSecondButtonReturn && self.legacy) return NSAlertAlternateReturn;
    return response;
}
- (void)dealloc {
    [_messageText release];
    [_informativeText release];
    [_buttonTitles release];
    [super dealloc];
}
@end

@interface Probe : NSObject
@property BOOL connected;
@property int commits;
@property int saves;
@property int disconnects;
@property int logCloses;
@end
static Probe *controller;

#define NSAlert FakeAlert
#define RDAtlantisMainController Probe
@implementation Probe
+ (instancetype)controller { return controller; }
- (BOOL)worldsAreConnected { return self.connected; }
- (void)commitOpenEditors { self.commits++; }
- (void)saveAllData {
    NSCAssert(self.commits == self.saves + 1, @"Editors commit before saving");
    self.saves++;
}
- (void)disconnectAllWorlds { self.disconnects++; }
- (void)closeAllLogs {
    NSCAssert(!self.connected, @"Disconnecting closes the logs of connected worlds");
    self.logCloses++;
}
METHOD
@end

int main(void) {
    @autoreleasepool {
        controller = [Probe new];
        for (NSNumber *connected in @[@NO, @YES]) {
            for (NSNumber *result in @[@(NSAlertFirstButtonReturn), @(NSAlertSecondButtonReturn),
                                        @(NSAlertErrorReturn), @(NSModalResponseAbort),
                                        @(4294967296LL + NSAlertFirstButtonReturn), @4294967297LL]) {
                response = result.integerValue;
                modalRuns = 0;
                controller.connected = connected.boolValue;
                controller.commits = 0;
                controller.saves = 0;
                controller.disconnects = 0;
                controller.logCloses = 0;
                NSApplicationTerminateReply reply = [controller applicationShouldTerminate:nil];
                NSCAssert(controller.logCloses == !connected.boolValue, @"Logs close when no world is connected");
                printf("%d %d %d %d\n", reply == NSTerminateNow,
                       controller.saves, controller.disconnects, modalRuns);
            }
        }
        NSCAssert([cancelKey isEqual:@"\e"], @"Escape cancels");
        [controller release];
    }
}
'''


class QuitConfirmationTests(unittest.TestCase):
    def test_only_explicit_quit_disconnects_worlds(self):
        method = re.search(
            r"^- \(NSApplicationTerminateReply\)applicationShouldTerminate:.*?^}",
            SOURCE.read_text(), re.M | re.S,
        )[0]
        with tempfile.TemporaryDirectory(prefix="atlantis-quit-probe.") as temp:
            path = Path(temp) / "probe.m"
            path.write_text(PROBE.replace("METHOD", method))
            binary = path.with_suffix("")
            subprocess.run(
                ["xcrun", "clang", "-Wno-deprecated-declarations", "-framework", "AppKit",
                 str(path), "-o", str(binary)],
                check=True,
            )
            lines = subprocess.check_output([binary], text=True).splitlines()
        self.assertEqual(lines, ["1 1 0 0"] * 6 + ["1 1 1 1"] + ["0 1 0 1"] * 5)


if __name__ == "__main__":
    unittest.main()
