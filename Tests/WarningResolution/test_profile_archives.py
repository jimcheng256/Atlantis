"""Compare the profile archive helpers with the deprecated keyed-archive calls.

The legacy section records what the deprecated calls do with valid, corrupt,
wrong-type and missing files. The helper section compiles the production
`Core/AtlantisProfile.m` and checks that its reader and writer match the
legacy format byte for byte, decode legacy files, and reject bad files
without raising.
"""

from pathlib import Path
import subprocess
import tempfile
import unittest


CORE = Path(__file__).resolve().parents[2] / "Core"

FIXTURE = r'''
#import <AppKit/AppKit.h>

@interface Fixture : NSObject <NSCoding>
@property (copy) NSString *name;
@property (retain) NSArray *items;
@property (retain) NSColor *color;
@end

@implementation Fixture
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super init])) {
        _name = [[coder decodeObjectForKey:@"name"] copy];
        _items = [[coder decodeObjectForKey:@"items"] retain];
        _color = [[coder decodeObjectForKey:@"color"] retain];
    }
    return self;
}
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:_name forKey:@"name"];
    [coder encodeObject:_items forKey:@"items"];
    [coder encodeObject:_color forKey:@"color"];
}
- (BOOL)matches:(id)other {
    return [other isKindOfClass:[Fixture class]] && [[other name] isEqual:_name] &&
        [[other items] isEqual:_items] && [[other color] isEqual:_color];
}
@end

static Fixture *makeFixture(void) {
    Fixture *fixture = [[[Fixture alloc] init] autorelease];
    fixture.name = @"Café fixture";
    fixture.items = @[@1, @"two", @{@"three": @[@3.5]}];
    fixture.color = [NSColor colorWithCalibratedRed:0.8 green:0.0 blue:0.8 alpha:1.0];
    return fixture;
}

static NSString *pathIn(NSString *directory, NSString *name) {
    return [directory stringByAppendingPathComponent:name];
}
'''

LEGACY = FIXTURE + r'''
int main(int argc, const char *argv[]) {
    @autoreleasepool {
        NSString *directory = @(argv[1]);
        NSString *valid = pathIn(directory, @"valid.akb");
        printf("write %d\n", [NSKeyedArchiver archiveRootObject:makeFixture() toFile:valid]);
        printf("read %d\n", [makeFixture() matches:[NSKeyedUnarchiver unarchiveObjectWithFile:valid]]);

        NSString *wrong = pathIn(directory, @"wrong.akb");
        [NSKeyedArchiver archiveRootObject:@"not a fixture" toFile:wrong];
        id root = [NSKeyedUnarchiver unarchiveObjectWithFile:wrong];
        printf("wrong-type %s\n", [root isKindOfClass:[NSString class]] ? "returns-string" : "other");

        NSString *corrupt = pathIn(directory, @"corrupt.akb");
        [@"not an archive" writeToFile:corrupt atomically:YES encoding:NSUTF8StringEncoding error:NULL];
        @try {
            id value = [NSKeyedUnarchiver unarchiveObjectWithFile:corrupt];
            printf("corrupt %s\n", value ? "value" : "nil");
        } @catch (NSException *exception) {
            printf("corrupt raises\n");
        }

        printf("missing %s\n", [NSKeyedUnarchiver unarchiveObjectWithFile:pathIn(directory, @"missing.akb")] ? "value" : "nil");
    }
    return 0;
}
'''

HELPERS = FIXTURE + r'''
#import "AtlantisProfile.h"

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        NSString *directory = @(argv[1]);
        NSString *legacy = pathIn(directory, @"legacy.akb");
        NSString *current = pathIn(directory, @"current.akb");
        [NSKeyedArchiver archiveRootObject:makeFixture() toFile:legacy];
        printf("write %d\n", RDAtlantisWriteArchive(makeFixture(), current));
        printf("same-bytes %d\n", [[NSData dataWithContentsOfFile:legacy] isEqual:[NSData dataWithContentsOfFile:current]]);
        printf("reads-legacy %d\n", [makeFixture() matches:RDAtlantisReadArchive(legacy, [Fixture class])]);
        printf("legacy-reads-current %d\n", [makeFixture() matches:[NSKeyedUnarchiver unarchiveObjectWithFile:current]]);

        NSString *wrong = pathIn(directory, @"wrong.akb");
        [NSKeyedArchiver archiveRootObject:@"not a fixture" toFile:wrong];
        NSString *corrupt = pathIn(directory, @"corrupt.akb");
        [@"not an archive" writeToFile:corrupt atomically:YES encoding:NSUTF8StringEncoding error:NULL];
        NSString *empty = pathIn(directory, @"empty.akb");
        [[NSData data] writeToFile:empty atomically:YES];
        for (NSString *name in @[@"wrong", @"corrupt", @"empty", @"missing"]) {
            @try {
                id value = RDAtlantisReadArchive(pathIn(directory, [name stringByAppendingPathExtension:@"akb"]), [Fixture class]);
                printf("%s %s\n", name.UTF8String, value ? "value" : "nil");
            } @catch (NSException *exception) {
                printf("%s raises\n", name.UTF8String);
            }
        }

        // A failed write leaves the existing archive in place.
        NSString *locked = pathIn(directory, @"locked");
        [[NSFileManager defaultManager] createDirectoryAtPath:locked withIntermediateDirectories:NO attributes:nil error:NULL];
        NSString *kept = pathIn(locked, @"kept.akb");
        [NSKeyedArchiver archiveRootObject:@"original" toFile:kept];
        NSData *before = [NSData dataWithContentsOfFile:kept];
        [[NSFileManager defaultManager] setAttributes:@{NSFilePosixPermissions: @0555} ofItemAtPath:locked error:NULL];
        BOOL wrote = RDAtlantisWriteArchive(makeFixture(), kept);
        [[NSFileManager defaultManager] setAttributes:@{NSFilePosixPermissions: @0755} ofItemAtPath:locked error:NULL];
        printf("locked-write %d kept %d\n", wrote, [before isEqual:[NSData dataWithContentsOfFile:kept]]);
        printf("missing-parent-write %d\n", RDAtlantisWriteArchive(makeFixture(), pathIn(directory, @"absent/file.akb")));
    }
    return 0;
}
'''


def run_probe(source, extra_sources=()):
    with tempfile.TemporaryDirectory() as directory:
        probe = Path(directory) / "probe.m"
        executable = Path(directory) / "probe"
        work = Path(directory) / "work"
        work.mkdir()
        probe.write_text(source)
        subprocess.run([
            "xcrun", "clang", "-Wno-deprecated-declarations", "-framework", "AppKit",
            "-I", str(CORE), str(probe), *map(str, extra_sources), "-o", str(executable),
        ], check=True)
        return subprocess.check_output([executable, str(work)], text=True, timeout=30).split("\n")


class ProfileArchiveTests(unittest.TestCase):
    def test_legacy_calls(self):
        self.assertEqual(run_probe(LEGACY)[:5], [
            "write 1",
            "read 1",
            "wrong-type returns-string",
            "corrupt nil",
            "missing nil",
        ])

    def test_helpers_match_legacy_format_and_reject_bad_files(self):
        self.assertEqual(run_probe(HELPERS, [CORE / "AtlantisProfile.m"])[:11], [
            "write 1",
            "same-bytes 1",
            "reads-legacy 1",
            "legacy-reads-current 1",
            "wrong nil",
            "corrupt nil",
            "empty nil",
            "missing nil",
            "locked-write 0 kept 1",
            "missing-parent-write 0",
            "",
        ])


if __name__ == "__main__":
    unittest.main()
