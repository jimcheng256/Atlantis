"""Verify the Play Sound panel replaces a sound only with one it can play."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest
import wave


SOURCE = Path(__file__).resolve().parents[2] / "Event System/Actions/Action-SoundPlay.m"
PROBE = r'''
#import <AppKit/AppKit.h>
#import <AVFoundation/AVFoundation.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static NSMutableDictionary *settings;
static NSString *selected;
static void (^complete)(NSModalResponse);
static NSMutableDictionary *RDAtlantisDefaults(void) { return settings; }
@interface NSMutableDictionary (DefaultsFixture)
- (NSString *)stringForKey:(NSString *)key;
@end
@implementation NSMutableDictionary (DefaultsFixture)
- (NSString *)stringForKey:(NSString *)key { return [self objectForKey:key]; }
@end

@interface Panel : NSObject
@property(nonatomic, copy) NSURL *directoryURL;
@property(copy) NSArray *allowedContentTypes;
@end
@implementation Panel
+ (instancetype)openPanel { return [[[self alloc] init] autorelease]; }
- (NSURL *)URL { return [NSURL fileURLWithPath:selected]; }
- (NSString *)directory { return [selected stringByDeletingLastPathComponent]; }
- (NSString *)filename { return selected; }
- (NSURL *)directoryURL { return [NSURL fileURLWithPath:[self directory] isDirectory:YES]; }
- (void)checkTypes:(NSArray *)types {
    NSArray *expected = @[@"wav", @"aif", @"aiff", @"snd", @"mp3", @"aac",
                          @"m4a", @"flac", @"caf"];
    NSMutableArray *mapped = [NSMutableArray array];
    for (NSString *extension in expected) {
        [mapped addObject:[UTType typeWithFilenameExtension:extension]];
    }
    NSCAssert([types isEqual:expected] || [types isEqual:mapped], @"Supported file types");
}
- (void)beginSheetForDirectory:(NSString *)path file:(NSString *)file types:(NSArray *)types
               modalForWindow:(NSWindow *)window modalDelegate:(id)owner
               didEndSelector:(SEL)selector contextInfo:(void *)context {
    [self checkTypes:types];
    IMP callback = [owner methodForSelector:selector];
    complete = [^(NSModalResponse result) {
        ((void (*)(id, SEL, id, int, void *))callback)(owner, selector, self, (int)result, context);
    } copy];
}
- (void)beginSheetModalForWindow:(NSWindow *)window completionHandler:(void (^)(NSModalResponse))handler {
    [self checkTypes:self.allowedContentTypes];
    complete = [handler copy];
}
- (void)cancel:(id)sender { complete(NSModalResponseCancel); }
- (void)orderOut:(id)sender {}
- (void)dealloc {
    [_directoryURL release];
    [_allowedContentTypes release];
    [super dealloc];
}
@end

@interface PanelHost : NSObject
- (NSWindow *)window;
@end
@implementation PanelHost
- (NSWindow *)window { return (NSWindow *)self; }
@end

#define NSOpenPanel Panel
@interface Probe : NSObject {
@public
    AVAudioPlayer *_rdSound;
    NSString *_rdSoundFilename;
    NSTextField *_rdSoundFilenameField;
    PanelHost *_rdInternalConfigurationView;
    NSOpenPanel *_rdOpenPanel;
    BOOL _rdPanelIsOpen;
    NSUInteger warnings;
}
- (void)browseForFile:(id)sender;
@end
@implementation Probe
- (void)showUnplayableSound:(NSString *)name {
    NSCAssert([name isEqual:[selected lastPathComponent]], @"Warn about the chosen file");
    warnings++;
}
METHODS
@end

int main(int argc, char **argv) {
    @autoreleasepool {
        settings = [NSMutableDictionary dictionary];
        [settings setObject:@"/previous" forKey:@"action.sound.lastDirectory"];
        Probe *probe = [Probe new];
        probe->_rdInternalConfigurationView = [[[PanelHost alloc] init] autorelease];
        probe->_rdSoundFilename = [@(argv[1]) retain];
        probe->_rdSound = [[AVAudioPlayer alloc] initWithContentsOfURL:[NSURL fileURLWithPath:probe->_rdSoundFilename] error:NULL];
        NSCAssert(probe->_rdSound != nil, @"Valid WAV fixture");

        NSArray *responses = @[@(NSModalResponseCancel), @(NSModalResponseOK), @(NSModalResponseOK)];
        NSArray *files = @[@(argv[2]), @(argv[1]), @(argv[2])];
        for (NSUInteger index = 0; index < responses.count; index++) {
            selected = files[index];
            [probe browseForFile:nil];
            NSCAssert(probe->_rdPanelIsOpen && complete, @"Sheet is pending");
            void (^pending)(NSModalResponse) = complete;
            [probe browseForFile:nil];
            NSCAssert(complete == pending, @"Ignore duplicate Browse while pending");
            complete([responses[index] integerValue]);
            [complete release];
            complete = nil;
            BOOL savedDirectory = [[settings objectForKey:@"action.sound.lastDirectory"] isEqual:[selected stringByDeletingLastPathComponent]];
            printf("%d %d %d %d %lu\n", [probe->_rdSoundFilename isEqual:@(argv[2])],
                probe->_rdSound != nil, savedDirectory, probe->_rdPanelIsOpen,
                (unsigned long)probe->warnings);
        }
        [probe->_rdSoundFilename release];
        [probe->_rdSound release];
        [probe release];
    }
}
'''


class SoundFilePanelTests(unittest.TestCase):
    def test_cancel_valid_and_invalid_selections(self):
        methods = re.findall(
            r"^- \((?:void|IBAction)\)\s*(?:openPanelDidEnd|completeSoundPanel|soundEditorWindowWillClose|browseForFile):.*?^}",
            SOURCE.read_text(), re.M | re.S,
        )
        self.assertIn(len(methods), (2, 3))
        with tempfile.TemporaryDirectory(prefix="atlantis-sound-panel.") as temp:
            directory = Path(temp)
            valid = directory / "working.wav"
            with wave.open(str(valid), "wb") as audio:
                audio.setparams((1, 2, 8000, 0, "NONE", "not compressed"))
                audio.writeframes(b"\0\0" * 800)
            invalid = directory / "other" / "broken.wav"
            invalid.parent.mkdir()
            invalid.write_bytes(b"Not a WAV file")
            source = directory / "probe.m"
            source.write_text(PROBE.replace("METHODS", "\n".join(methods)))
            binary = source.with_suffix("")
            subprocess.run(
                ["xcrun", "clang", "-Wno-incompatible-pointer-types", "-framework", "AppKit",
                 "-framework", "AVFoundation", "-framework", "UniformTypeIdentifiers",
                 str(source), "-o", str(binary)],
                check=True,
            )
            output = subprocess.check_output([binary, valid, invalid], text=True)
        self.assertEqual(output.splitlines(), ["0 1 0 0 0", "0 1 1 0 0", "0 1 0 0 1"])
