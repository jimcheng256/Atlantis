"""Verify MCCP input slices fit zlib's fields, including past 4 GB of input."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[2] / "Filter System/RDCompressionFilter.m"
PROBE = r'''
#import <Foundation/Foundation.h>
#include <zlib.h>

INFLATE_CONSTANTS

// The hosted tests decompress real streams. They can't hold gigabytes of
// input, so this checks the arithmetic alone.
static void check(NSUInteger inputLength, NSUInteger consumed, uInt unused) {
    z_stream stream = {0};
    z_stream *_rdStream = &stream;
    SLICE
    INPUT_ASSIGNMENT
    OUTPUT_ASSIGNMENT
    printf("%u %u", stream.avail_in, stream.avail_out);
    stream.avail_in = unused;
    CONSUMED
    printf(" %lu\n", (unsigned long)consumed);
}

int main(void) {
    check(4999, 0, 1);
    check(65536, 0, 0);
    check(65537, 0, 2);
    check(65537, 65536, 0);
    check((1ULL << 32) + 4, 0, 0);
    check((1ULL << 32) + 4, 1ULL << 32, 0);
}
'''


class MCCPBufferSizeTests(unittest.TestCase):
    def test_zlib_fields_and_consumed_prefix(self):
        source = SOURCE.read_text()
        parts = {
            "INFLATE_CONSTANTS": "\n".join(re.findall(r"^#define RD_INFLATE_\w+ .*$", source, re.M)),
            "SLICE": re.search(r"uInt slice = [^;]+;", source)[0],
            "INPUT_ASSIGNMENT": re.search(r"_rdStream->avail_in = [^;]+;", source)[0],
            "OUTPUT_ASSIGNMENT": re.search(r"_rdStream->avail_out = [^;]+;", source)[0],
            "CONSUMED": re.search(r"consumed \+= [^;]+;", source)[0],
        }
        probe = PROBE
        for name, text in parts.items():
            probe = probe.replace(name, text)
        with tempfile.TemporaryDirectory(prefix="atlantis-mccp-sizes.") as temp:
            path = Path(temp) / "probe.m"
            path.write_text(probe)
            binary = path.with_suffix("")
            subprocess.run(
                ["xcrun", "clang", "-framework", "Foundation", str(path), "-o", str(binary)],
                check=True,
            )
            lines = subprocess.check_output([binary], text=True).splitlines()
        self.assertEqual(lines, [
            "4999 16384 4998", "65536 16384 65536", "65536 16384 65534",
            "1 16384 65537", "65536 16384 65536", "4 16384 4294967300",
        ])


if __name__ == "__main__":
    unittest.main()
