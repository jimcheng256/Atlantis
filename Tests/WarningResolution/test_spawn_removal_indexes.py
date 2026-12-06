"""Exercise the Spawn editor's record identity across its removal sheet callback."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[2] / "Preferences/World/WorldSpawnEditor.m"


def probe_source():
    editor = SOURCE.read_text().split("@implementation WorldSpawnEditor", 1)[1]
    methods = re.findall(
        r"^- \([^)]+\)\s*(?:(?:removeSpawn|handleRemoveResult):[^\n]*|currentSelectedSpawn)\n\{.*?^\}",
        editor, re.M | re.S,
    )
    if len(methods) not in (2, 3):
        raise ValueError(f"Expected the selection helper and removal action in {SOURCE}")
    return r'''
#import <AppKit/AppKit.h>

static void (^completeSheet)(NSModalResponse);
static NSString *cancelKey;

@interface AlertFixture : NSObject
@property(copy) NSString *messageText;
@property(copy) NSString *informativeText;
@property(retain) NSMutableArray *buttonTitles;
@end
@implementation AlertFixture
- (instancetype)init {
    self = [super init];
    if (self) self.buttonTitles = [NSMutableArray array];
    return self;
}
- (NSButton *)addButtonWithTitle:(NSString *)title {
    [self.buttonTitles addObject:title];
    return (NSButton *)self;
}
- (void)setKeyEquivalent:(NSString *)key { cancelKey = key; }
- (void)beginSheetModalForWindow:(NSWindow *)window completionHandler:(void (^)(NSModalResponse))handler {
    NSArray *expectedButtons = @[@"Yes", @"No"];
    NSCAssert([self.messageText isEqual:@"Really Remove?"], @"Original heading");
    NSCAssert([self.informativeText isEqual:@"Removing this spawn or folder will remove it and all its children."], @"Original message");
    NSCAssert([self.buttonTitles isEqual:expectedButtons] && [cancelKey isEqual:@"\e"], @"Button order and Escape");
    completeSheet = [handler copy];
}
- (void)dealloc {
    [_messageText release];
    [_informativeText release];
    [_buttonTitles release];
    [super dealloc];
}
@end

#define NSAlert AlertFixture
@interface WindowFixture : NSObject
- (BOOL)makeFirstResponder:(id)responder;
@end
@implementation WindowFixture
- (BOOL)makeFirstResponder:(id)responder { return YES; }
@end

@interface OutlineFixture : NSObject
@property (retain) NSWindow *window;
@property NSInteger selectedRow, lookedUpRow, deselectedRow, currentRow;
@property (retain) NSObject *record;
@property NSUInteger reloads;
@end
@implementation OutlineFixture
- (id)itemAtRow:(NSInteger)row {
    self.lookedUpRow = row;
    return self.record;
}
- (NSInteger)rowForItem:(id)item {
    NSCAssert(item == self.record, @"Use the originally selected record");
    return self.currentRow;
}
- (void)deselectRow:(NSInteger)row { self.deselectedRow = row; }
- (void)reloadData { self.reloads++; }
@end

typedef NSObject WorldSpawnRecord;

@interface SpawnRemovalProbe : NSObject {
@public
    OutlineFixture *_rdSpawnList;
    WorldSpawnRecord *_rdRootSpawn;
    void *savedContext;
    SEL savedCallback;
    NSUInteger removals;
}
- (void)removeSpawn:(id)sender;
@end
@implementation SpawnRemovalProbe
- (void)askQuestion:(NSString *)question info:(NSString *)info action:(SEL)callback context:(void *)context {
    savedContext = context;
    savedCallback = callback;
}
- (void)traverseAndRemove:(WorldSpawnRecord *)record {
    NSCAssert(record == _rdSpawnList.record, @"Remove the originally selected record");
    removals++;
}
''' + "\n".join(methods) + r'''
@end

int main(int argc, char **argv) {
    @autoreleasepool {
        SpawnRemovalProbe *probe = [[[SpawnRemovalProbe alloc] init] autorelease];
        OutlineFixture *outline = [[[OutlineFixture alloc] init] autorelease];
        outline.selectedRow = strtoll(argv[1], NULL, 10);
        outline.currentRow = strtoll(argv[4], NULL, 10);
        outline.record = [[[NSObject alloc] init] autorelease];
        outline.lookedUpRow = outline.deselectedRow = -2;
        if (atoi(argv[3])) {
            outline.window = (NSWindow *)[[[WindowFixture alloc] init] autorelease];
        }
        probe->_rdSpawnList = outline;

        @autoreleasepool {
            [probe removeSpawn:nil];
        }
        if (!probe->savedContext && !completeSheet) {
            puts("no sheet");
            return 0;
        }

        NSModalResponse response = strtoll(argv[2], NULL, 10);
        if (completeSheet) {
            completeSheet(response);
            [completeSheet release];
        } else {
            NSCAssert(probe->savedContext == outline.record, @"Capture the original record");
            int legacyResponse = response == NSAlertFirstButtonReturn ? NSAlertDefaultReturn : NSAlertAlternateReturn;
            IMP callback = [probe methodForSelector:probe->savedCallback];
            ((void (*)(id, SEL, NSAlert *, int, void *))callback)(
                probe, probe->savedCallback, nil, legacyResponse, probe->savedContext);
        }
        printf("%ld %ld %lu %lu\n", (long)outline.lookedUpRow,
               (long)outline.deselectedRow, (unsigned long)probe->removals, (unsigned long)outline.reloads);
    }
}
'''


class SpawnRemovalIndexTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        temporary = tempfile.TemporaryDirectory(prefix="atlantis-spawn-removal-indexes.")
        cls.addClassCleanup(temporary.cleanup)
        source = Path(temporary.name) / "probe.m"
        cls.executable = source.with_suffix("")
        source.write_text(probe_source())
        subprocess.run(
            ["xcrun", "clang", "-Wno-deprecated-declarations", "-framework", "Cocoa",
             str(source), "-o", str(cls.executable)],
            check=True,
        )

    def run_probe(self, row, confirmed, *, window=True, current_row=None, response=None):
        if current_row is None:
            current_row = row
        if response is None:
            response = 1000 if confirmed else 1001
        return subprocess.check_output(
            [self.executable, str(row), str(response), str(int(window)), str(current_row)],
            text=True,
        ).strip()

    def test_confirm_preserves_wide_outline_indexes(self):
        for row in (2, 2**32 + 2, 2**62 + 2):
            with self.subTest(row=row):
                self.assertEqual(self.run_probe(row, True), f"{row} {row} 1 1")

    def test_confirm_removes_the_record_after_it_moves_or_becomes_hidden(self):
        self.assertEqual(self.run_probe(2, True, current_row=4), "2 4 1 1")
        self.assertEqual(self.run_probe(2, True, current_row=-1), "2 -2 1 1")

    def test_cancel_and_missing_selection_do_not_remove_a_record(self):
        self.assertEqual(self.run_probe(2, False), "2 -2 0 0")
        self.assertEqual(self.run_probe(-1, True), "no sheet")

    def test_unexpected_responses_do_not_confirm(self):
        for response in (-1001, 1, 2**32 + 1000):
            self.assertEqual(self.run_probe(2, False, response=response), "2 -2 0 0")

    def test_detached_editor_does_not_start_a_sheet(self):
        self.assertEqual(self.run_probe(2, True, window=False), "no sheet")


if __name__ == "__main__":
    unittest.main()
