"""Verify the MCCP timer delivers decompressed output in order."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]
PROBE = r'''
#import <Foundation/Foundation.h>
#include <zlib.h>

enum { AtlantisServerMud = 2 };

@interface RDAtlantisFilter : NSObject
- (void)filterInput:(id)data;
@end
@implementation RDAtlantisFilter
- (void)filterInput:(id)data {}
@end

@interface RecordingFilter : RDAtlantisFilter {
@public
    NSMutableData *received;
}
@end
@implementation RecordingFilter
- (instancetype)init {
    if ((self = [super init])) received = [NSMutableData new];
    return self;
}
- (void)filterInput:(id)data {
    if ([data isKindOfClass:[NSData class]]) [received appendData:data];
}
- (void)dealloc {
    [received release];
    [super dealloc];
}
@end

@class ProbeCompression;
@interface World : NSObject {
@public
    NSArray *_rdInputFilters;
    NSMutableData *output;
    NSDate *_rdLastNetActivity;
    NSData *_rdHoldoverBlock;
    NSStringEncoding _rdInputEncoding;
    NSInteger _rdServerCodebase;
}
- (void)handleData:(NSData *)data;
AFTER_FILTER_DECLARATION
- (BOOL)isConnected;
- (void)compress:(BOOL)enabled;
- (void)outputStatus:(NSString *)message toSpawn:(NSString *)spawn;
- (void)disconnectWithMessage:(NSString *)reason;
@end

@interface ProbeCompression : RDAtlantisFilter {
    World *_world;
    z_stream *_rdStream;
    NSMutableData *_rdHoldoverBuffer;
    BOOL _rdCompress;
}
- (instancetype)initWithWorld:(World *)world;
- (void)compressTimerFired:(NSTimer *)timer;
- (void)compress:(BOOL)enabled;
- (BOOL)hasPendingInput;
@end

@implementation ProbeCompression
- (instancetype)initWithWorld:(World *)world {
    if ((self = [super init])) {
        _world = world;
        _rdStream = calloc(1, sizeof(z_stream));
        if (inflateInit(_rdStream) != Z_OK) abort();
        _rdHoldoverBuffer = [NSMutableData new];
        _rdCompress = YES;
    }
    return self;
}
- (World *)world { return _world; }
- (void)compress:(BOOL)enabled { _rdCompress = enabled; }
- (BOOL)hasPendingInput { return _rdHoldoverBuffer.length > 0; }
- (void)dealloc {
    if (_rdCompress) inflateEnd(_rdStream);
    free(_rdStream);
    [_rdHoldoverBuffer release];
    [super dealloc];
}
FILTER_METHODS
@end

@implementation World
- (BOOL)isConnected { return YES; }
- (void)compress:(BOOL)enabled { [[_rdInputFilters firstObject] compress:enabled]; }
- (void)outputStatus:(NSString *)message toSpawn:(NSString *)spawn { abort(); }
- (void)disconnectWithMessage:(NSString *)reason { abort(); }
- (void)handleOutput:(NSAttributedString *)text {
    [output appendData:[text.string dataUsingEncoding:NSUTF8StringEncoding]];
}
WORLD_METHODS
@end

int main(int argc, char **argv) {
    @autoreleasepool {
        World *world = [World new];
        world->output = [NSMutableData new];
        world->_rdInputEncoding = NSUTF8StringEncoding;
        ProbeCompression *filter = [[ProbeCompression alloc] initWithWorld:world];
        RecordingFilter *nextFilter = [[[RecordingFilter alloc] init] autorelease];
        world->_rdInputFilters = @[filter, nextFilter];
        NSMutableData *expected = [NSMutableData data];
        if (argc > 1) {
            // Generate printable, deterministic text that compresses to more than one batch.
            uint32_t random = 1;
            for (int row = 0; row < 1600; row++) {
                uint8_t line[80];
                for (NSUInteger column = 0; column < sizeof(line) - 1; column++) {
                    random = random * 1664525U + 1013904223U;
                    line[column] = ' ' + (random >> 24) % 95;
                }
                line[sizeof(line) - 1] = '\n';
                [expected appendBytes:line length:sizeof(line)];
            }
        }
        else {
            for (int index = 0; index < 10000; index++) {
                [expected appendData:[@"MCCP2 repeated text for the catch-up test.\n" dataUsingEncoding:NSUTF8StringEncoding]];
            }
        }
        unsigned long compressedLength = compressBound(expected.length);
        NSMutableData *wire = [NSMutableData dataWithLength:compressedLength];
        if (compress(wire.mutableBytes, &compressedLength, expected.bytes, expected.length) != Z_OK) abort();
        if (argc > 1 && compressedLength <= 65536) abort();
        wire.length = compressedLength;
        NSData *tail = [@"plain tail\n" dataUsingEncoding:NSUTF8StringEncoding];
        [wire appendData:tail];
        [expected appendData:tail];
        [world handleData:wire];
        BOOL requiredCatchup = [filter hasPendingInput];
        for (int tick = 0; tick < 100 && [filter hasPendingInput]; tick++) {
            [filter compressTimerFired:nil];
        }
        printf("catch-up %d filter match %d output match %d pending %d\n",
               requiredCatchup,
               [nextFilter->received isEqualToData:expected],
               [world->output isEqualToData:expected], [filter hasPendingInput]);
        [world->output release];
        [world->_rdLastNetActivity release];
        [world->_rdHoldoverBlock release];
        [filter release];
        [world release];
    }
}
'''


def method(source, selector):
    return re.search(r"^-\s*\(void\)\s*" + selector + r"[^;\n]*\n\{.*?^}", source, re.M | re.S)[0]


class MCCPCatchupTests(unittest.TestCase):
    def test_timer_delivers_all_output_and_plain_tail(self):
        filters = (ROOT / "Filter System/RDCompressionFilter.m").read_text()
        world = (ROOT / "Worlds/RDAtlantisWorldInstance.m").read_text()
        world_methods = method(world, r"handleData:\(NSData \*\)data(?=\n)")
        declaration = ""
        if "afterFilter:" in world:
            declaration = "- (void)handleData:(NSData *)data afterFilter:(RDAtlantisFilter *)filter;"
            world_methods += "\n" + method(world, r"handleData:\(NSData \*\)data afterFilter:")
        probe = PROBE.replace("AFTER_FILTER_DECLARATION", declaration)
        probe = probe.replace("WORLD_METHODS", world_methods).replace(
            "FILTER_METHODS",
            method(filters, "compressTimerFired:") + "\n" + method(filters, "filterInput:"),
        )
        with tempfile.TemporaryDirectory(prefix="atlantis-mccp-catchup.") as temp:
            path = Path(temp) / "probe.m"
            path.write_text(probe)
            binary = path.with_suffix("")
            subprocess.run(
                ["xcrun", "clang", "-framework", "Foundation", str(path), "-lz", "-o", str(binary)],
                check=True,
            )
            for arguments in ([], ["bounded-input"]):
                with self.subTest(arguments=arguments):
                    result = subprocess.check_output([binary, *arguments], text=True)
                    self.assertEqual(result, "catch-up 1 filter match 1 output match 1 pending 0\n")


if __name__ == "__main__":
    unittest.main()
