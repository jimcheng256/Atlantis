"""Exercise the production uploaders with real files and a controlled timer."""

from pathlib import Path
import os
import re
import subprocess
import tempfile
import unittest


UPLOAD = Path(__file__).resolve().parents[2] / "Upload System"
PROBE = r'''
#import <Foundation/Foundation.h>
#include <ctype.h>

static NSUInteger registrations, removals, scheduledTimers, finishes, opens, closes;
static NSMutableArray *messages;

@interface RDAtlantisWorldInstance : NSObject
@property(retain) id uploader;
- (void)addUploader:(id)uploader;
- (void)removeUploader:(id)uploader;
- (void)handleStatusOutput:(NSString *)output;
- (void)sendString:(NSString *)value;
@end

@implementation RDAtlantisWorldInstance
- (void)addUploader:(id)uploader { registrations++; self.uploader = uploader; }
- (void)removeUploader:(id)uploader { removals++; self.uploader = nil; }
- (void)handleStatusOutput:(NSString *)output { finishes++; }
- (void)sendString:(NSString *)value { [messages addObject:value]; }
- (void)dealloc {
    [_uploader release];
    [super dealloc];
}
@end

@interface TimerFixture : NSObject
+ (instancetype)scheduledTimerWithTimeInterval:(NSTimeInterval)interval
    target:(id)target selector:(SEL)selector userInfo:(id)info repeats:(BOOL)repeats;
- (void)invalidate;
@end
@implementation TimerFixture
+ (instancetype)scheduledTimerWithTimeInterval:(NSTimeInterval)interval
    target:(id)target selector:(SEL)selector userInfo:(id)info repeats:(BOOL)repeats {
    NSCAssert(interval == 0.01 && repeats && selector == @selector(fireTimer), @"Upload timer contract");
    scheduledTimers++;
    return [[[self alloc] init] autorelease];
}
- (void)invalidate {}
@end

static FILE *trackedOpen(const char *path, const char *mode) {
    FILE *file = fopen(path, mode);
    if (file) opens++;
    return file;
}
static int trackedClose(FILE *file) {
    NSCAssert(file != NULL && closes < opens, @"Close each open file once");
    closes++;
    return fclose(file);
}

#define NSTimer TimerFixture
#define fopen trackedOpen
#define fclose trackedClose

UPLOADER_CLASSES

int main(int argc, char **argv) {
    @autoreleasepool {
        if (strcmp(argv[3], "reference") == 0) {
            const char *contents = [[NSData dataWithContentsOfFile:@(argv[2])] bytes];
            NSString *value = [NSString stringWithCString:contents];
            printf("<%s>", value.UTF8String);
            return 0;
        }

        messages = [NSMutableArray array];
        RDAtlantisWorldInstance *world = [RDAtlantisWorldInstance new];
        Class type = strcmp(argv[1], "code") == 0 ? CodeUploader.class : TextfileUploader.class;
        UploadEngine *uploader = [[type alloc] initWithFile:@(argv[2])
            forWorld:world atInterval:0.01 withPrefix:@"<" suffix:@">"];
        if (strcmp(argv[3], "missing") == 0) {
            NSCAssert(!uploader, @"An unopened file must fail initialization");
            NSCAssert(!world.uploader && !registrations && !scheduledTimers, @"No upload may start");
            NSCAssert(!messages.count && !opens && !closes, @"No reads or sends");
        } else if (strcmp(argv[3], "teardown") == 0) {
            NSCAssert(uploader && opens == 1 && !closes, @"An open file belongs to the uploader");
            world.uploader = nil;
        } else {
            NSCAssert(uploader && world.uploader == uploader && registrations == 1 && scheduledTimers == 1,
                @"A valid upload starts once");
            for (NSUInteger tick = 0; world.uploader && tick < 5; tick++) {
                [uploader fireTimer];
            }
            NSCAssert(!world.uploader && removals == 1 && finishes == 1, @"End of file finishes once");
            if (strcmp(argv[3], "finished") == 0) {
                [uploader finishUpload];
                [uploader fireTimer];
                NSCAssert(removals == 1 && finishes == 1, @"Repeated teardown is quiet");
            }
            for (NSString *message in messages) {
                NSData *bytes = [message dataUsingEncoding:NSUTF8StringEncoding];
                fwrite(bytes.bytes, 1, bytes.length, stdout);
            }
        }
        [uploader release];
        [world release];
        NSCAssert(opens == closes, @"Teardown balances the open file");
    }
}
'''


class UploaderFileStartupTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        temporary = tempfile.TemporaryDirectory(prefix="atlantis-uploader-startup.")
        cls.addClassCleanup(temporary.cleanup)
        directory = Path(temporary.name)
        declarations = []
        implementations = []
        for name in ("UploadEngine", "CodeUploader", "TextfileUploader"):
            declarations.append(re.search(
                rf"^@interface {name}\b.*?^@end", (UPLOAD / f"{name}.h").read_text(), re.M | re.S,
            )[0])
            implementations.append(re.search(
                rf"^@implementation {name}\b.*?^@end", (UPLOAD / f"{name}.m").read_text(), re.M | re.S,
            )[0])
        source = directory / "probe.m"
        source.write_text(PROBE.replace("UPLOADER_CLASSES", "\n".join(declarations + implementations)))
        cls.binary = source.with_suffix("")
        compiler = ["xcrun", "clang", "-Wno-deprecated-declarations", "-framework", "Foundation"]
        subprocess.run([*compiler, str(source), "-o", str(cls.binary)], check=True)
        cls.sanitized_binary = source.with_name("probe-asan")
        subprocess.run(
            [*compiler, "-fsanitize=address", str(source), "-o", str(cls.sanitized_binary)],
            check=True,
        )
        cls.file = directory / "sample.txt"
        cls.file.write_bytes(b"# ignored in code\r\n  first\r\n-\nsecond\n")
        cls.unicode_file = directory / "café.txt"
        cls.unicode_file.write_bytes(cls.file.read_bytes())
        cls.missing = directory / "missing.txt"

    def test_missing_files_do_not_register_or_schedule_an_upload(self):
        for mode in ("code", "text"):
            with self.subTest(mode=mode):
                subprocess.run([self.binary, mode, self.missing, "missing"], check=True)

    @unittest.skipIf(os.geteuid() == 0, "Root can read files without read permission")
    def test_unreadable_files_do_not_register_or_schedule_an_upload(self):
        path = self.file.with_name("unreadable.txt")
        path.write_bytes(self.file.read_bytes())
        path.chmod(0)
        try:
            for mode in ("code", "text"):
                with self.subTest(mode=mode):
                    subprocess.run([self.binary, mode, path, "missing"], check=True)
        finally:
            path.chmod(0o600)

    def test_teardown_closes_a_file_before_any_tick(self):
        for mode in ("code", "text"):
            with self.subTest(mode=mode):
                self.assertEqual(subprocess.check_output([self.binary, mode, self.file, "teardown"]), b"")

    def test_valid_uploads_keep_their_exact_output(self):
        self.assertEqual(subprocess.check_output([self.binary, "code", self.file, "valid"]),
                         b"<first><second>")
        self.assertEqual(subprocess.check_output([self.binary, "text", self.file, "valid"]),
                         b"<# ignored in code\r\n><  first\r\n><-\n><second\n>")

    def test_file_system_paths_support_non_ascii_names(self):
        self.assertEqual(subprocess.check_output([self.binary, "code", self.unicode_file, "valid"]),
                         b"<first><second>")
        self.assertEqual(subprocess.check_output([self.binary, "text", self.unicode_file, "valid"]),
                         b"<# ignored in code\r\n><  first\r\n><-\n><second\n>")

    def test_formatted_upload_preserves_legacy_decoding_for_non_ascii_bytes(self):
        path = self.file.with_name("encoded.txt")
        for payload in (b"caf\x8e", b"\xff"):
            with self.subTest(payload=payload):
                path.write_bytes(payload + b"\0")
                expected = subprocess.check_output([self.binary, "code", path, "reference"])
                path.write_bytes(payload + b"\n")
                self.assertEqual(subprocess.check_output([self.binary, "code", path, "valid"]), expected)

    def test_formatted_upload_reads_utf8(self):
        path = self.file.with_name("utf8.txt")
        path.write_bytes("café\n".encode())
        self.assertEqual(subprocess.check_output([self.binary, "code", path, "valid"]), "<café>".encode())

    def test_blank_lines_are_trimmed_without_reading_before_the_buffer(self):
        path = self.file.with_name("blank-lines.txt")
        path.write_bytes(b"\r\n\nfirst\r\n-\n\nsecond\n")
        self.assertEqual(
            subprocess.check_output([self.sanitized_binary, "code", path, "valid"]),
            b"<first><second>",
        )

    def test_finishing_twice_neither_closes_nor_sends_twice(self):
        for mode, expected in (
            ("code", b"<first><second>"),
            ("text", b"<# ignored in code\r\n><  first\r\n><-\n><second\n>"),
        ):
            with self.subTest(mode=mode):
                self.assertEqual(subprocess.check_output([self.binary, mode, self.file, "finished"]), expected)
