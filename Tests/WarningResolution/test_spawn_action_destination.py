"""Check the routing attributes produced by Copy or Move to Spawn."""

from pathlib import Path
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]
ACTION = ROOT / "Event System/Actions/Action-TextSpawn.m"

FIXTURE = r'''
#import "Action-TextSpawn.h"
#import "AtlantisState.h"

@implementation NSString (LiteralExpansionFixture)
- (NSString *)expandWithDataIn:(NSDictionary *)data { return self; }
@end

@interface ProbeState : NSObject
@property (nonatomic, retain) NSMutableAttributedString *stringData;
@end

@implementation ProbeState
- (NSDictionary *)data { return @{}; }
- (RDAtlantisSpawn *)spawn { return nil; }
- (id)world { return nil; }
@end

int main(int argc, char **argv)
{
    @autoreleasepool {
        Action_TextSpawn *action = [[[Action_TextSpawn alloc] init] autorelease];
        ProbeState *state = [[[ProbeState alloc] init] autorelease];
        state.stringData = [[[NSMutableAttributedString alloc] initWithString:@"incoming"] autorelease];
        NSRange range = NSMakeRange(0, state.stringData.length);
        [state.stringData addAttribute:@"RDExtraSpawns" value:@[@"Earlier"] range:range];
        [state.stringData addAttribute:@"RDExtraSpawnMove" value:@NO range:range];

        BOOL hasDestination = strcmp(argv[1], "missing") != 0;
        if (hasDestination)
            [action setValue:[NSString stringWithUTF8String:argv[2]] forKey:@"rdSpawnPath"];
        BOOL move = strcmp(argv[1], "copy") != 0;
        [action setValue:@(!move) forKey:@"rdCopyText"];

        @try {
            if ([action executeForState:(AtlantisState *)state])
                return 1;
        } @catch (NSException *exception) {
            fprintf(stderr, "%s\n", exception.reason.UTF8String);
            return 2;
        }

        NSDictionary *attrs = [state.stringData attributesAtIndex:0 effectiveRange:NULL];
        NSArray *destinations = hasDestination ? @[@"Earlier", [NSString stringWithUTF8String:argv[2]]] : @[@"Earlier"];
        return !([state.stringData.string isEqualToString:@"incoming"] &&
                 [attrs[@"RDExtraSpawns"] isEqual:destinations] &&
                 (attrs[@"RDCopiedSpawns"] != nil) == (hasDestination && !move) &&
                 [attrs[@"RDExtraSpawnMove"] boolValue] == (hasDestination && move));
    }
}
'''


class SpawnActionDestinationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        temp = tempfile.TemporaryDirectory(prefix="atlantis-spawn-destination.")
        cls.addClassCleanup(temp.cleanup)
        directory = Path(temp.name)
        (directory / "RDAtlantisSpawn.h").write_text(
            "@interface RDAtlantisSpawn : NSObject\n- (NSView *)view;\n@end\n"
        )
        (directory / "RDAtlantisWorldInstance.h").write_text(
            "@class RDAtlantisSpawn;\n@interface RDAtlantisWorldInstance : NSObject\n"
            "- (void)handleStatusOutput:(NSString *)string;\n"
            "- (void)handleStatusOutput:(NSString *)string onSpawn:(RDAtlantisSpawn *)spawn;\n@end\n"
        )
        source = directory / "probe.m"
        source.write_text(FIXTURE)
        cls.executable = directory / "probe"
        subprocess.run([
            "xcrun", "clang", "-framework", "AppKit", "-I", str(directory),
            "-I", str(ROOT / "Event System"), "-I", str(ROOT / "Event System/Actions"),
            "-I", str(ROOT / "Event Configuration Kit"), "-I", str(ROOT / "Extensions"),
            str(source), str(ACTION), str(ROOT / "Event System/BaseAction.m"),
            "-o", str(cls.executable),
        ], check=True)

    def test_missing_destination_keeps_existing_routing(self):
        subprocess.run([self.executable, "missing", ""], check=True)

    def test_explicit_destinations_keep_copy_and_move_behavior(self):
        for operation in ("copy", "move"):
            for destination in ("", "Configured"):
                with self.subTest(operation=operation, destination=destination):
                    subprocess.run([self.executable, operation, destination], check=True)
