"""Verify the startup and world removal calls against disposable files."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]
SITES = {
    "startup": ("Core/RDAtlantisMainController.m", "[atlantisPlistFile stringByExpandingTildeInPath]"),
    "world": ("Worlds/WorldCollection.m", "filename"),
}
PROBE = r'''
#import <Foundation/Foundation.h>

static void removeFixture(NSString *filename) {
    NSString *atlantisPlistFile = filename;
    REMOVAL
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        NSString *directory = @(argv[1]);
        NSString *filename = [directory stringByAppendingPathComponent:@"fixture.awd"];
        NSString *neighbor = [directory stringByAppendingPathComponent:@"neighbor.awd"];
        NSData *contents = [@"fixture" dataUsingEncoding:NSUTF8StringEncoding];
        if (![contents writeToFile:filename atomically:YES] ||
            ![contents writeToFile:neighbor atomically:YES])
            return 1;
        removeFixture(filename);
        removeFixture(filename);
        return [[NSFileManager defaultManager] fileExistsAtPath:filename] ||
               ![[NSData dataWithContentsOfFile:neighbor] isEqualToData:contents];
    }
}
'''


class FileRemovalTests(unittest.TestCase):
    def test_removes_only_the_requested_path_and_tolerates_missing_file(self):
        for name, (path, argument) in SITES.items():
            with self.subTest(name=name), tempfile.TemporaryDirectory(prefix="atlantis-removal-") as temp:
                source = (ROOT / path).read_text()
                pattern = (
                    r"\[\[NSFileManager defaultManager\] remove(?:File|Item)AtPath:"
                    + re.escape(argument)
                    + r" (?:handler|error):(?:NULL|nil)\];"
                )
                removal, = re.findall(pattern, source)
                probe = Path(temp) / "probe.m"
                binary = probe.with_suffix("")
                probe.write_text(PROBE.replace("REMOVAL", removal))
                subprocess.run(
                    ["xcrun", "clang", "-Wno-deprecated-declarations", "-framework", "Foundation",
                     str(probe), "-o", str(binary)], check=True,
                )
                subprocess.run([str(binary), temp], check=True)


if __name__ == "__main__":
    unittest.main()
