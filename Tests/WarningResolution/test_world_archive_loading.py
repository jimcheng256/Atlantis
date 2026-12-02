"""Exercise the production archive-loading loop with disposable fixtures."""

from pathlib import Path
import os
import re
import subprocess
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[2] / "Worlds/WorldCollection.m"
PROBE = r'''
#import <Foundation/Foundation.h>

@interface RDAtlantisWorldPreferences : NSObject <NSCoding>
@end
@implementation RDAtlantisWorldPreferences
- (instancetype)initWithCoder:(NSCoder *)coder { return [super init]; }
- (void)encodeWithCoder:(NSCoder *)coder {}
@end

@interface WorldCollection : NSObject {
@public
    NSMutableArray *_rdWorlds;
    NSString *_worldDirectory;
}
- (NSUInteger)count;
- (void)sortWorlds;
- (void)addDefaultWorlds;
@end
@implementation WorldCollection
- (NSUInteger)count { return [_rdWorlds count]; }
- (void)sortWorlds {}
- (void)addDefaultWorlds { [_rdWorlds addObject:@"defaults"]; }
LOADER
@end

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        NSString *directory = @(argv[1]);
        WorldCollection *collection = [[WorldCollection alloc] init];
        collection->_rdWorlds = [NSMutableArray array];
        collection->_worldDirectory = directory;
        NSString *valid = [directory stringByAppendingPathComponent:@"valid.awd"];
        NSString *wrongType = [directory stringByAppendingPathComponent:@"wrong-type.awd"];
        NSString *corrupt = [directory stringByAppendingPathComponent:@"corrupt.awd"];
        id world = [[RDAtlantisWorldPreferences alloc] init];
        if (![NSKeyedArchiver archiveRootObject:world toFile:valid])
            return 1;
        if (argc > 2 &&
            (![NSKeyedArchiver archiveRootObject:@"wrong type" toFile:wrongType] ||
             ![[NSData data] writeToFile:corrupt atomically:YES]))
            return 2;
        LOAD
        if ([collection count] != 1 ||
            ![[collection->_rdWorlds firstObject] isKindOfClass:[RDAtlantisWorldPreferences class]])
            return 3;
        CHECK_REJECTED
    }
}
'''


class WorldArchiveLoadingTests(unittest.TestCase):
    def run_loader(self, mixed):
        source = Path(os.environ.get("ATLANTIS_WORLD_ARCHIVE_TEST_SOURCE", SOURCE)).read_text()
        loader = re.search(r"^- \(void\) loadAllWorlds\n.*?(?=^- \(void\) doAutoconnects)", source, re.M | re.S)[0]
        code = PROBE.replace("LOADER", loader)
        if mixed:
            code = code.replace("LOAD", "NSArray *rejected = [collection loadWorldsReturningRejectedArchivePaths];")
            code = code.replace("CHECK_REJECTED", "return ![rejected isEqualToArray:@[corrupt, wrongType]];")
        else:
            code = code.replace("LOAD", "[collection loadAllWorlds];").replace("CHECK_REJECTED", "return 0;")
        with tempfile.TemporaryDirectory(prefix="atlantis-world-loading-") as temp:
            probe = Path(temp) / "probe.m"
            binary = probe.with_suffix("")
            probe.write_text(code)
            subprocess.run(
                ["xcrun", "clang", "-Wno-deprecated-declarations", "-framework", "Foundation",
                 str(probe), "-o", str(binary)], check=True,
            )
            subprocess.run([str(binary), temp] + (["mixed"] if mixed else []), check=True)

    def test_loads_legacy_archive(self):
        self.run_loader(mixed=False)

    def test_rejects_wrong_root_and_corrupt_archive(self):
        self.run_loader(mixed=True)
