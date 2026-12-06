"""Exercise the production world archive writers with disposable fixtures.

The probe extracts `saveAllWorlds`, `saveDirtyWorlds` and `saveWorld:` from
`Worlds/WorldCollection.m` and runs them against stub worlds. It checks which
worlds each writer saves, that the bytes match `archiveRootObject:toFile:`,
that encoding clears the dirty flag, and that a failed write keeps the
existing archive. Run it before and after changing the writers.
"""

from pathlib import Path
import os
import re
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "Worlds/WorldCollection.m"
PROBE = r'''
#import <Foundation/Foundation.h>
#import "AtlantisProfile.h"

@interface RDAtlantisWorldPreferences : NSObject <NSCoding>
@property (copy) NSString *uuid;
@property BOOL expiring;
@property BOOL dirty;
@property BOOL temporary;
@end
@implementation RDAtlantisWorldPreferences
- (id)preferenceForKey:(NSString *)key withCharacter:(NSString *)character {
    return [key isEqualToString:@"atlantis.world.temporary"] ? @(self.temporary) : nil;
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super init])) _uuid = [[coder decodeObjectForKey:@"uuid"] copy];
    return self;
}
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:_uuid forKey:@"uuid"];
    // The production world clears its dirty flag while encoding.
    self.dirty = NO;
}
@end

@interface WorldCollection : NSObject {
@public
    NSMutableArray *_rdWorlds;
    NSString *_worldDirectory;
}
@end
@implementation WorldCollection
- (BOOL)createDirectoriesToFile:(NSString *)filename {
    return [[NSFileManager defaultManager] createDirectoryAtPath:[filename stringByDeletingLastPathComponent]
        withIntermediateDirectories:YES attributes:nil error:NULL];
}
WRITERS
@end

static RDAtlantisWorldPreferences *world(NSString *uuid) {
    RDAtlantisWorldPreferences *result = [[[RDAtlantisWorldPreferences alloc] init] autorelease];
    result.uuid = uuid;
    return result;
}

static NSString *saved(NSString *directory) {
    NSArray *names = [[[NSFileManager defaultManager] contentsOfDirectoryAtPath:directory error:NULL]
        sortedArrayUsingSelector:@selector(compare:)];
    return names.count ? [names componentsJoinedByString:@","] : @"-";
}

static void clear(NSString *directory) {
    [[NSFileManager defaultManager] removeItemAtPath:directory error:NULL];
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        NSString *base = @(argv[1]);
        NSString *directory = [base stringByAppendingPathComponent:@"worlds"];
        WorldCollection *collection = [[WorldCollection alloc] init];
        collection->_worldDirectory = directory;

        RDAtlantisWorldPreferences *plain = world(@"plain");
        RDAtlantisWorldPreferences *expiring = world(@"expiring");
        expiring.expiring = YES;
        RDAtlantisWorldPreferences *unnamed = world(nil);
        RDAtlantisWorldPreferences *temporary = world(@"temporary");
        temporary.temporary = YES;
        collection->_rdWorlds = [NSMutableArray arrayWithObjects:plain, expiring, unnamed, temporary, nil];

        plain.dirty = YES;
        [collection saveAllWorlds];
        printf("all %s dirty %d\n", saved(directory).UTF8String, plain.dirty);

        NSString *reference = [base stringByAppendingPathComponent:@"reference.awd"];
        [NSKeyedArchiver archiveRootObject:plain toFile:reference];
        NSString *plainPath = [directory stringByAppendingPathComponent:@"plain.awd"];
        printf("same-bytes %d\n", [[NSData dataWithContentsOfFile:reference] isEqual:[NSData dataWithContentsOfFile:plainPath]]);

        clear(directory);
        plain.dirty = YES;
        temporary.dirty = NO;
        [collection saveDirtyWorlds];
        printf("dirty %s cleared %d\n", saved(directory).UTF8String, !plain.dirty);

        clear(directory);
        [collection saveWorld:temporary];
        [collection saveWorld:expiring];
        printf("skipped %s\n", saved(directory).UTF8String);
        [collection saveWorld:plain];
        printf("single %s\n", saved(directory).UTF8String);

        // A write into a read-only directory keeps the existing archive.
        NSData *before = [NSData dataWithContentsOfFile:plainPath];
        plain.uuid = @"plain";
        [[NSFileManager defaultManager] setAttributes:@{NSFilePosixPermissions: @0555} ofItemAtPath:directory error:NULL];
        @try {
            [collection saveWorld:plain];
            printf("locked kept %d\n", [before isEqual:[NSData dataWithContentsOfFile:plainPath]]);
        } @catch (NSException *exception) {
            printf("locked raises\n");
        }
        [[NSFileManager defaultManager] setAttributes:@{NSFilePosixPermissions: @0755} ofItemAtPath:directory error:NULL];
    }
    return 0;
}
'''


class WorldArchiveSavingTests(unittest.TestCase):
    def test_writers_select_worlds_and_keep_the_legacy_format(self):
        source = Path(os.environ.get("ATLANTIS_WORLD_ARCHIVE_TEST_SOURCE", SOURCE)).read_text()
        writers = re.search(r"^- \(void\) saveAllWorlds\n.*?(?=^- \(void\) addDefaultWorlds)", source, re.M | re.S)[0]
        with tempfile.TemporaryDirectory(prefix="atlantis-world-saving-") as temp:
            probe = Path(temp) / "probe.m"
            binary = probe.with_suffix("")
            probe.write_text(PROBE.replace("WRITERS", writers))
            subprocess.run([
                "xcrun", "clang", "-Wno-deprecated-declarations", "-framework", "Foundation",
                "-I", str(ROOT / "Core"), str(probe), str(ROOT / "Core/AtlantisProfile.m"), "-o", str(binary),
            ], check=True)
            output = subprocess.check_output([str(binary), temp], text=True, timeout=30)

        self.assertEqual(output.splitlines(), [
            "all plain.awd,temporary.awd dirty 0",
            "same-bytes 1",
            "dirty plain.awd cleared 1",
            "skipped -",
            "single plain.awd",
            "locked kept 1",
        ])


if __name__ == "__main__":
    unittest.main()
