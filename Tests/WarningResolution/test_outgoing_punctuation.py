"""Verify the outgoing punctuation substitutions preserve encoded bytes."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[2] / "Worlds/RDAtlantisWorldInstance.m"
PROBE = r'''
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <string.h>

static NSData *encodedInput(NSString *input, NSStringEncoding encoding)
{
    NSMutableString *baseString = [[input mutableCopy] autorelease];
    ELLIPSIS_REPLACEMENT
    if (![baseString canBeConvertedToEncoding:encoding]) {
        FALLBACK_REPLACEMENTS
    }
    return [baseString dataUsingEncoding:encoding allowLossyConversion:YES];
}

int main(int argc, const char **argv)
{
    @autoreleasepool {
        NSStringEncoding encoding = strcmp(argv[1], "ascii") == 0
            ? NSASCIIStringEncoding : NSUTF8StringEncoding;
        NSData *bytes = encodedInput(@"say … – ‘a’ “b”", encoding);
        fwrite(bytes.bytes, 1, bytes.length, stdout);
    }
}
'''


class OutgoingPunctuationTests(unittest.TestCase):
    def test_ascii_fallback_and_utf8_output_bytes(self):
        method = SOURCE.read_text().split("- (void) processInputString:", 1)[1]
        replacements = re.findall(
            r"^ *\[baseString replaceOccurrencesOfString:\[NSString stringWithCString:.*;$",
            method.split("- (void) sendString:", 1)[0],
            re.M,
        )
        self.assertEqual(len(replacements), 6)
        probe = PROBE.replace("ELLIPSIS_REPLACEMENT", replacements[0]).replace(
            "FALLBACK_REPLACEMENTS", "\n".join(replacements[1:])
        )
        with tempfile.TemporaryDirectory(prefix="atlantis-outgoing-punctuation.") as directory:
            source = Path(directory) / "probe.m"
            source.write_text(probe)
            binary = source.with_suffix("")
            subprocess.run(
                ["xcrun", "clang", "-Wno-deprecated-declarations", "-framework",
                 "Foundation", str(source), "-o", str(binary)],
                check=True,
            )
            self.assertEqual(
                subprocess.check_output([binary, "ascii"]), b"say ... - 'a' \"b\""
            )
            self.assertEqual(
                subprocess.check_output([binary, "utf8"]), "say ... – ‘a’ “b”".encode()
            )
