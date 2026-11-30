"""Exercise the directory creation methods of the logging and archive paths."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]
SOURCES = {
    "MainController": "Core/RDAtlantisMainController.m",
    "FileManagerExtension": "Extensions/NSFileManagerExtensions.m",
    "Log": "Log System/RDLogType.m",
    "WorldCollection": "Worlds/WorldCollection.m",
}


def probe_source():
    implementations = []
    for name, filename in SOURCES.items():
        source = (ROOT / filename).read_text()
        match = re.search(r"^- \(BOOL\) createDirectoriesToFile[^\n]*\n\{.*?^\}", source, re.M | re.S)
        if match is None:
            raise ValueError(f"Missing directory creation method in {filename}")
        method = match[0].replace(
            "createDirectoriesToFile\n{\n", "createDirectoriesToFile:(NSString *)filename\n{\n"
        ).replace("[self filename]", "filename")
        implementations.append(f"""
@interface {name} : NSObject
- (BOOL)createDirectoriesToFile:(NSString *)filename;
@end
@implementation {name}
{method}
@end
""")
    classes = ", ".join(f"[{name} class]" for name in SOURCES)
    return "#import <Foundation/Foundation.h>\n" + "".join(implementations) + """
int main(int argc, char **argv) {
    @autoreleasepool {
        NSString *root = [NSString stringWithUTF8String:argv[1]];
        for (Class type in @[""" + classes + """]) {
            id probe = [type new];
            NSString *base = [root stringByAppendingPathComponent:NSStringFromClass(type)];
            NSString *path = [base stringByAppendingPathComponent:@"nested/log.txt"];
            BOOL created = [probe createDirectoriesToFile:path];
            BOOL repeated = [probe createDirectoriesToFile:path];
            NSString *blocker = [base stringByAppendingPathComponent:@"nested/blocker"];
            if (![@"existing file" writeToFile:blocker atomically:YES encoding:NSUTF8StringEncoding error:NULL])
                return 1;
            BOOL blocked = [probe createDirectoriesToFile:[blocker stringByAppendingPathComponent:@"child/log.txt"]];
            printf("%s %d %d %d\\n", NSStringFromClass(type).UTF8String, created, repeated, blocked);
        }
    }
}
"""


class DirectoryCreationTest(unittest.TestCase):
    def test_creates_only_missing_parents_and_rejects_file_blockers(self):
        with tempfile.TemporaryDirectory(prefix="atlantis-directory-creation.") as directory:
            root = Path(directory)
            source = root / "probe.m"
            executable = root / "probe"
            source.write_text(probe_source())
            subprocess.run(
                ["xcrun", "clang", "-Wno-deprecated-declarations", "-Wno-nonnull",
                 "-framework", "Foundation", str(source), "-o", str(executable)],
                check=True,
            )
            result = subprocess.check_output([str(executable), str(root)], text=True)
            self.assertEqual(result.splitlines(), [f"{name} 1 1 0" for name in SOURCES])
            for name in SOURCES:
                nested = root / name / "nested"
                self.assertTrue(nested.is_dir())
                self.assertFalse((nested / "log.txt").exists())
                self.assertEqual((nested / "blocker").read_text(), "existing file")


if __name__ == "__main__":
    unittest.main()
