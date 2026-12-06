"""Exercise the Play Sound action's file-picker completion with a WAV fixture."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest
import wave


SOURCE = Path(__file__).resolve().parents[2] / "Event System/Actions/Action-SoundPlay.m"
FIXTURE = r'''
#import <AppKit/AppKit.h>
#import <AVFoundation/AVFoundation.h>
#include <assert.h>

static NSUserDefaults *defaults;
static NSUserDefaults *RDAtlantisDefaults(void) { return defaults; }

@interface Panel : NSObject
@property (copy) NSString *filename;
@property (copy) NSString *directory;
@end
@implementation Panel
- (NSURL *)URL { return [NSURL fileURLWithPath:self.filename]; }
- (NSURL *)directoryURL { return [NSURL fileURLWithPath:self.directory isDirectory:YES]; }
- (void)dealloc { [_filename release]; [_directory release]; [super dealloc]; }
@end

@interface Field : NSObject
@property (copy) NSString *stringValue;
@end
@implementation Field
- (void)dealloc { [_stringValue release]; [super dealloc]; }
@end

@interface SoundProbe : NSObject {
@public
    AVAudioPlayer *_rdSound;
    NSString *_rdSoundFilename;
    Field *_rdSoundFilenameField;
    BOOL _rdPanelIsOpen;
    NSOpenPanel *_rdOpenPanel;
}
@end
@implementation SoundProbe
COMPLETION
@end

int main(int argc, char **argv) {
    @autoreleasepool {
        NSString *suite = [[NSUUID UUID] UUIDString];
        defaults = [[NSUserDefaults alloc] initWithSuiteName:suite];
        SoundProbe *probe = [[[SoundProbe alloc] init] autorelease];
        Panel *panel = [[[Panel alloc] init] autorelease];
        Field *field = [[[Field alloc] init] autorelease];
        probe->_rdSoundFilenameField = field;
        probe->_rdPanelIsOpen = YES;
        probe->_rdSoundFilename = [@"original.wav" retain];
        field.stringValue = probe->_rdSoundFilename;
        panel.filename = [NSString stringWithUTF8String:argv[1]];
        panel.directory = [panel.filename stringByDeletingLastPathComponent];

        @try {
            [probe completeSoundPanel:(NSOpenPanel *)panel response:NSModalResponseCancel];
            assert(!probe->_rdPanelIsOpen && !probe->_rdSound);
            assert([probe->_rdSoundFilename isEqualToString:@"original.wav"]);
            assert([field.stringValue isEqualToString:@"original.wav"]);
            assert(![defaults objectForKey:@"action.sound.lastDirectory"]);

            if (strcmp(argv[2], "accept") == 0) {
                probe->_rdPanelIsOpen = YES;
                [probe completeSoundPanel:(NSOpenPanel *)panel response:NSModalResponseOK];
                assert(!probe->_rdPanelIsOpen);
                assert([probe->_rdSoundFilename isEqualToString:panel.filename]);
                assert([field.stringValue isEqualToString:panel.filename]);
                assert([[defaults stringForKey:@"action.sound.lastDirectory"] isEqualToString:panel.directory]);
                assert([probe->_rdSound isKindOfClass:[AVAudioPlayer class]] && probe->_rdSound.duration > 0);
                [probe->_rdSound release];
            }
        } @catch (NSException *exception) {
            fprintf(stderr, "%s: %s\n", exception.name.UTF8String, exception.reason.UTF8String);
            return 1;
        } @finally {
            [probe->_rdSoundFilename release];
            [defaults removePersistentDomainForName:suite];
            [defaults release];
        }
    }
}
'''


class SoundPickerTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        temporary = tempfile.TemporaryDirectory(prefix="atlantis-sound-picker.")
        cls.addClassCleanup(temporary.cleanup)
        root = Path(temporary.name)
        method = re.search(r"^- \(void\)completeSoundPanel:[^\n]+\n\{.*?^}", SOURCE.read_text(), re.M | re.S)[0]
        probe = root / "probe.m"
        probe.write_text(FIXTURE.replace("COMPLETION", method))
        cls.binary = root / "probe"
        cls.audio = root / "sample.wav"
        with wave.open(str(cls.audio), "wb") as audio:
            audio.setparams((1, 2, 8000, 0, "NONE", "not compressed"))
            audio.writeframes(b"\0\0" * 800)
        subprocess.run(
            ["xcrun", "clang", "-framework", "AppKit", "-framework", "AVFoundation",
             str(probe), "-o", str(cls.binary)], check=True,
        )

    def test_cancel_preserves_the_selection(self):
        subprocess.run([self.binary, self.audio, "cancel"], check=True)

    def test_accept_loads_the_selected_sound(self):
        subprocess.run([self.binary, self.audio, "accept"], check=True)
