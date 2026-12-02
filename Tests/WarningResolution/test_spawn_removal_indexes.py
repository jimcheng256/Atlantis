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
    if len(methods) != 3:
        raise ValueError(f"Expected the selection helper, removal action, and callback in {SOURCE}")
    return r'''
#import <AppKit/AppKit.h>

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
        if (!probe->savedContext) {
            puts("no sheet");
            return 0;
        }

        NSCAssert(probe->savedContext == outline.record, @"Capture the original record");
        IMP callback = [probe methodForSelector:probe->savedCallback];
        ((void (*)(id, SEL, NSAlert *, int, void *))callback)(
            probe, probe->savedCallback, nil, atoi(argv[2]), probe->savedContext);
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

    def run_probe(self, row, confirmed, *, window=True, current_row=None):
        if current_row is None:
            current_row = row
        return subprocess.check_output(
            [self.executable, str(row), str(int(confirmed)), str(int(window)), str(current_row)],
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

    def test_detached_editor_does_not_start_a_sheet(self):
        self.assertEqual(self.run_probe(2, True, window=False), "no sheet")


if __name__ == "__main__":
    unittest.main()
