"""Verify MCP required-token validation before any packet state is touched."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[2] / "Filter System/RDMCPFilter.m"
PROBE = r'''
#import <Foundation/Foundation.h>

@class MCPMessage;

static void parse(NSString *line, NSMutableAttributedString *realString) {
    NSString *tempString = [line stringByTrimmingCharactersInSet:[NSCharacterSet newlineCharacterSet]];
    @try {
        PREAMBLE
        if (![mcpCommand isEqualToString:@"mcp"] && ![mcpCommand isEqualToString:@"edit"]) {
            (void)[tempArray objectAtIndex:1];
        }
        puts("parse");
    } @catch (NSException *exception) {
        puts("exception");
    }
}

static void check(NSString *line) {
    NSMutableAttributedString *realString = [[[NSMutableAttributedString alloc] initWithString:line] autorelease];
    parse(line, realString);
    if (!realString.length) puts("discard");
}

int main(void) {
    @autoreleasepool {
        for (NSString *line in @[@"#$#\n", @"#$#*\n", @"#$#: \n", @"#$#example\n",
                                  @"#$#example", @"#$#mcp\n", @"#$#edit\n",
                                  @"#$#example session-value\n"]) {
            check(line);
        }
    }
}
'''


class MCPRequiredTokenTests(unittest.TestCase):
    def test_missing_tokens_are_discarded_before_parsing(self):
        # Validation ends at the first check for a legacy edit.
        preamble = re.search(
            r"(?:int|NSUInteger) position = 3;.*?(?=            if \(\[mcpCommand isEqualToString:@\"edit\"\])",
            SOURCE.read_text(), re.S,
        )[0]
        with tempfile.TemporaryDirectory(prefix="atlantis-mcp-tokens.") as temp:
            path = Path(temp) / "probe.m"
            path.write_text(PROBE.replace("PREAMBLE", preamble))
            binary = path.with_suffix("")
            subprocess.run(
                ["xcrun", "clang", "-framework", "Foundation", str(path), "-o", str(binary)],
                check=True,
            )
            result = subprocess.run([binary], text=True, capture_output=True, check=True)
        self.assertEqual(result.stdout.splitlines(), ["discard"] * 5 + ["parse"] * 3)
        for field, count in {"command": 1, "multiline tag": 2, "session key": 1}.items():
            self.assertEqual(result.stderr.count(f"Discarding malformed MCP message: missing {field}."), count)
        self.assertNotIn("session-value", result.stderr)


if __name__ == "__main__":
    unittest.main()
