"""Exercise command history retention and cursor bounds."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[2] / "Worlds/RDAtlantisWorldInstance.m"
PROBE = r'''
#import <Foundation/Foundation.h>
#include <limits.h>

@interface WideHistory : NSObject
@end
@implementation WideHistory
- (NSUInteger)count { return (1ULL << 32) + 151; }
- (id)objectAtIndex:(NSUInteger)index { return @"other"; }
- (void)insertObject:(id)object atIndex:(NSUInteger)index {}
- (void)removeObjectsInRange:(NSRange)range {
    printf("trim %lu %lu\n", (unsigned long)range.location, (unsigned long)range.length);
}
@end

@interface Probe : NSObject {
    NSMutableArray *_rdCommandHistory;
    int _rdHistoryPointer;
}
- (void)run;
@end

@implementation Probe
METHODS
- (void)run {
    _rdCommandHistory = [NSMutableArray new];
    [self setCommandHistoryPoint:0];
    printf("empty %d\n", _rdHistoryPointer);
    for (int number = 0; number < 152; number++) {
        [self addToCommandHistory:[NSString stringWithFormat:@"%d", number]];
    }
    [self addToCommandHistory:@"151"];
    printf("history %lu %s %s\n", (unsigned long)_rdCommandHistory.count,
           [[_rdCommandHistory firstObject] UTF8String], [[_rdCommandHistory lastObject] UTF8String]);
    [self setCommandHistoryPoint:INT_MAX];
    printf("last %d\n", _rdHistoryPointer);
    [self setCommandHistoryPoint:-5];
    printf("negative %d\n", _rdHistoryPointer);
    [_rdCommandHistory release];

    _rdCommandHistory = (NSMutableArray *)[WideHistory new];
    [self addToCommandHistory:@"command"];
    [self setCommandHistoryPoint:INT_MAX];
    printf("wide %d\n", _rdHistoryPointer);
    [_rdCommandHistory release];
}
@end

int main(void) {
    @autoreleasepool {
        Probe *probe = [Probe new];
        [probe run];
        [probe release];
    }
}
'''


class CommandHistoryCountsTests(unittest.TestCase):
    def test_retains_newest_commands_and_validates_cursor(self):
        source = SOURCE.read_text()
        methods = "\n".join(
            re.search(r"^- \(void\) " + name + r":[^\n]+\n\{.*?^}", source, re.M | re.S)[0]
            for name in ("addToCommandHistory", "setCommandHistoryPoint")
        )
        with tempfile.TemporaryDirectory(prefix="atlantis-history-counts.") as temp:
            path = Path(temp) / "probe.m"
            path.write_text(PROBE.replace("METHODS", methods))
            binary = path.with_suffix("")
            subprocess.run(
                ["xcrun", "clang", "-framework", "Foundation", str(path), "-o", str(binary)],
                check=True,
            )
            lines = subprocess.check_output([binary], text=True).splitlines()
        self.assertEqual(lines, [
            "empty -1", "history 150 151 2", "last 149", "negative -1",
            "trim 150 4294967297", "wide 2147483647",
        ])


if __name__ == "__main__":
    unittest.main()
