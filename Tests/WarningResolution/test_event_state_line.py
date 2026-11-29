"""Verify event state retains the receive line and exposes edits to its caller."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[2] / "Event System/AtlantisState.m"
PROBE = r'''
#import <Foundation/Foundation.h>

@interface NSAttributedString (ProbeAML)
- (NSString *)stringAsAML;
@end
@implementation NSAttributedString (ProbeAML)
- (NSString *)stringAsAML {
    return [NSString stringWithFormat:@"<line>%@</line>", self.string];
}
@end

@interface StateProbe : NSObject {
@public
    NSMutableAttributedString *_rdEventLine;
    NSMutableDictionary *_rdScriptSafeData;
}
@end
@implementation StateProbe
- (void)setExtraData:(id)data forKey:(NSString *)key {
    [_rdScriptSafeData setObject:data forKey:key];
}
METHODS
@end

int main(void) {
    @autoreleasepool {
        StateProbe *state = [[[StateProbe alloc] init] autorelease];
        state->_rdScriptSafeData = [NSMutableDictionary dictionary];
        NSMutableAttributedString *first = [[NSMutableAttributedString alloc] initWithString:@"first"];
        NSMutableAttributedString *next = [[NSMutableAttributedString alloc] initWithString:@"猫"];
        [state resetForString:first];
        [state resetForString:next];
        printf("same %d\n", [state stringData] == next);
        printf("plain %s\n", [state->_rdScriptSafeData[@"event.line"] UTF8String]);
        printf("markup %s\n", [state->_rdScriptSafeData[@"event.script.lineAML"] UTF8String]);
        [state setStringData:[[[NSAttributedString alloc] initWithString:@"edited"] autorelease]];
        printf("old %s\n", first.string.UTF8String);
        printf("caller %s\n", next.string.UTF8String);
        printf("markup %s\n", [state->_rdScriptSafeData[@"event.script.lineAML"] UTF8String]);
        [state->_rdEventLine release];
        [first release];
        [next release];
    }
}
'''


class EventStateLineTests(unittest.TestCase):
    def test_reset_and_edit_share_receive_line(self):
        source = SOURCE.read_text()
        methods = [
            re.search(r"^-\s*\([^\n]+\)\s*" + name + r"[^\n]*\n\{.*?^}", source, re.M | re.S)[0]
            for name in ("stringData", "setStringData", "resetForString")
        ]
        with tempfile.TemporaryDirectory(prefix="atlantis-event-line.") as temp:
            path = Path(temp) / "probe.m"
            path.write_text(PROBE.replace("METHODS", "\n".join(methods)))
            binary = path.with_suffix("")
            subprocess.run(
                ["xcrun", "clang", "-framework", "Foundation", str(path), "-o", str(binary)],
                check=True,
            )
            lines = subprocess.check_output([binary]).decode("utf-8").splitlines()
        self.assertEqual(lines, [
            "same 1", "plain 猫", "markup <line>猫</line>", "old first",
            "caller edited", "markup <line>edited</line>",
        ])


if __name__ == "__main__":
    unittest.main()
