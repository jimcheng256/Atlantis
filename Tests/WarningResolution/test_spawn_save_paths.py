"""Verify the spawn editor builds independent paths from an immutable root."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[2] / "Preferences/World/WorldSpawnEditor.m"
PROBE = r'''
#import <Foundation/Foundation.h>

@interface WorldSpawnRecord : NSObject {
    NSString *_name;
    NSArray *_children;
}
- (instancetype)initWithName:(NSString *)name children:(NSArray *)children;
- (NSString *)name;
- (NSArray *)subSpawns;
- (NSArray *)patterns;
- (NSArray *)exceptions;
- (int)weight;
- (BOOL)activity;
- (int)lines;
- (NSString *)prefix;
- (BOOL)statusBar;
@end

@implementation WorldSpawnRecord
- (instancetype)initWithName:(NSString *)name children:(NSArray *)children {
    self = [super init];
    if (self) {
        _name = [name copy];
        _children = [children copy];
    }
    return self;
}
- (NSString *)name { return _name; }
- (NSArray *)subSpawns { return _children; }
- (NSArray *)patterns { return nil; }
- (NSArray *)exceptions { return nil; }
- (int)weight { return 0; }
- (BOOL)activity { return NO; }
- (int)lines { return 0; }
- (NSString *)prefix { return nil; }
- (BOOL)statusBar { return NO; }
- (void)dealloc {
    [_name release];
    [_children release];
    [super dealloc];
}
@end

@interface RDSpawnConfigRecord : NSObject
@property(readonly, copy) NSString *path;
@end

@implementation RDSpawnConfigRecord
- (instancetype)initWithPath:(NSString *)path forPatterns:(NSArray *)patterns
    withExceptions:(NSArray *)exceptions weight:(int)weight defaultsActive:(BOOL)active
    activePatterns:(NSArray *)activePatterns maxLines:(int)lines prefix:(NSString *)prefix
    statusBar:(BOOL)statusBar {
    self = [super init];
    if (self)
        _path = [path copy];
    return self;
}
- (void)dealloc {
    [_path release];
    [super dealloc];
}
@end

@interface EditorProbe : NSObject {
@public
    WorldSpawnRecord *_rdRootSpawn;
}
- (NSDictionary *)buildSpawnDictionary;
@end

@implementation EditorProbe
SAVE_METHODS
@end

static WorldSpawnRecord *record(NSString *name, NSArray *children) {
    return [[[WorldSpawnRecord alloc] initWithName:name children:children] autorelease];
}

int main(void) {
    @autoreleasepool {
        EditorProbe *editor = [[[EditorProbe alloc] init] autorelease];
        editor->_rdRootSpawn = record(@"root", nil);
        printf("empty %lu\n", (unsigned long)[[editor buildSpawnDictionary] count]);

        WorldSpawnRecord *nested = record(@"猫", @[record(@"deep", nil)]);
        editor->_rdRootSpawn = record(@"root", @[
            record(@"first", @[nested, record(@"sibling", nil)]),
            record(@"second", nil),
        ]);
        NSDictionary *saved = [editor buildSpawnDictionary];
        for (NSString *key in [[saved allKeys] sortedArrayUsingSelector:@selector(compare:)]) {
            printf("%s = %s\n", key.UTF8String, [[saved objectForKey:key] path].UTF8String);
        }
    }
}
'''


class SpawnSavePathTests(unittest.TestCase):
    def test_root_nested_and_sibling_paths(self):
        methods = re.search(
            r"^- \(void\) buildSpawnDictionary:.*?^- \(NSDictionary \*\) buildSpawnDictionary\n\{.*?^}",
            SOURCE.read_text(), re.M | re.S,
        )[0]
        with tempfile.TemporaryDirectory(prefix="atlantis-spawn-save.") as temp:
            path = Path(temp) / "probe.m"
            path.write_text(PROBE.replace("SAVE_METHODS", methods))
            binary = path.with_suffix("")
            subprocess.run(
                ["xcrun", "clang", "-framework", "Foundation", str(path), "-o", str(binary)],
                check=True,
            )
            lines = subprocess.check_output([binary]).decode("utf-8").splitlines()
        self.assertEqual(lines, [
            "empty 0",
            "first = first",
            "first:sibling = first:sibling",
            "first:猫 = first:猫",
            "first:猫:deep = first:猫:deep",
            "second = second",
        ])


if __name__ == "__main__":
    unittest.main()
