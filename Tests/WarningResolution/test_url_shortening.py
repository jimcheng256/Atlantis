"""Exercise URL shortening without contacting TinyURL.

The helper test compiles `Misc/RDURLShortener.m` with a stub URL protocol
and checks the request it builds and the replies it accepts. The filter
test extracts `filterOutput:` from `Filter System/RDURLFilter.m` and runs
it against a stub shortener. Set ATLANTIS_URL_FILTER_TEST_SOURCE to run
the filter test against another revision of the filter. The old filter
calls its own `shrinkURL:`, which the probe maps to the same stub, using
the empty string the old code produced when a request failed.
"""

from pathlib import Path
import os
import re
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]
FILTER = ROOT / "Filter System/RDURLFilter.m"

HELPER_PROBE = r'''
#import <Foundation/Foundation.h>
#import "RDURLShortener.h"

static NSString *s_mode;
static NSURL *s_seen;

@interface StubProtocol : NSURLProtocol
@end
@implementation StubProtocol
+ (BOOL)canInitWithRequest:(NSURLRequest *)request { return YES; }
+ (NSURLRequest *)canonicalRequestForRequest:(NSURLRequest *)request { return request; }
- (void)startLoading {
    [s_seen release];
    s_seen = [self.request.URL retain];
    if ([s_mode isEqualToString:@"hang"])
        return;
    NSInteger status = [s_mode isEqualToString:@"error"] ? 500 : 200;
    NSString *body = @{@"ok": @"https://tinyurl.com/abc123\n", @"error": @"https://tinyurl.com/abc123",
                       @"http": @"http://tinyurl.com/abc123", @"html": @"<html>Error</html>",
                       @"other": @"https://example.com/abc123", @"empty": @""}[s_mode];
    NSHTTPURLResponse *response = [[[NSHTTPURLResponse alloc] initWithURL:self.request.URL statusCode:status
        HTTPVersion:@"HTTP/1.1" headerFields:nil] autorelease];
    [self.client URLProtocol:self didReceiveResponse:response cacheStoragePolicy:NSURLCacheStorageNotAllowed];
    [self.client URLProtocol:self didLoadData:[body dataUsingEncoding:NSUTF8StringEncoding]];
    [self.client URLProtocolDidFinishLoading:self];
}
- (void)stopLoading {}
@end

int main(void) {
    @autoreleasepool {
        NSURLSessionConfiguration *configuration = [NSURLSessionConfiguration ephemeralSessionConfiguration];
        configuration.protocolClasses = @[[StubProtocol class]];
        NSURLSession *session = [NSURLSession sessionWithConfiguration:configuration];
        NSString *input = @"https://example.org/a b?x=1&y=2+3#frag~@!$'()*,;é";
        for (NSString *mode in @[@"ok", @"http", @"html", @"other", @"empty", @"error", @"hang"]) {
            s_mode = mode;
            NSDate *start = [NSDate date];
            NSString *result = RDShortenURLUsingSession(input, session, 0.5);
            printf("%s %s %s\n", mode.UTF8String, result ? result.UTF8String : "nil",
                   -[start timeIntervalSinceNow] < 3.0 ? "prompt" : "slow");
        }
        NSString *legacy = [(NSString *)CFURLCreateStringByAddingPercentEscapes(kCFAllocatorDefault,
            (CFStringRef)input, NULL, CFSTR(":/?=&+#"), kCFStringEncodingUTF8) autorelease];
        printf("request %s\n", s_seen.absoluteString.UTF8String);
        printf("legacy-escaping %d\n", [s_seen.absoluteString
            isEqualToString:[@"https://tinyurl.com/api-create.php?url=" stringByAppendingString:legacy]]);
    }
    return 0;
}
'''

FILTER_PROBE = r'''
#import <Foundation/Foundation.h>

static NSString *s_result;
static NSMutableArray *s_requests;
static NSUserDefaults *s_defaults;

static NSUserDefaults *RDAtlantisDefaults(void) { return s_defaults; }
static NSString *RDShortenURL(NSString *url) {
    [s_requests addObject:url];
    return s_result;
}

@interface Probe : NSObject
- (void) filterOutput:(id)output;
@end
@implementation Probe
- (NSString *) shrinkURL:(NSString *)input {
    NSString *result = RDShortenURL(input);
    return [(result ? result : @"") retain];
}
METHOD
@end

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        s_defaults = [[NSUserDefaults alloc] initWithSuiteName:@"atlantis-url-shortening-probe"];
        [s_defaults setBool:YES forKey:@"atlantis.input.urlAutoshrink"];
        [s_defaults setObject:@20 forKey:@"atlantis.input.urlMaxLen"];
        s_requests = [NSMutableArray array];
        Probe *probe = [[Probe new] autorelease];
        NSMutableArray *cases = [NSMutableArray array];
        for (int index = 1; index + 1 < argc; index += 2)
            [cases addObject:@[@(argv[index]), @(argv[index + 1])]];
        for (NSArray *entry in cases) {
            s_result = [entry[0] isEqualToString:@"ok"] ? @"https://tinyurl.com/abc123" : nil;
            [s_requests removeAllObjects];
            NSMutableString *command = [[entry[1] mutableCopy] autorelease];
            [probe filterOutput:command];
            printf("%s | %s\n", command.UTF8String,
                   s_requests.count ? [s_requests componentsJoinedByString:@","].UTF8String : "-");
        }
        [s_defaults removePersistentDomainForName:@"atlantis-url-shortening-probe"];
    }
    return 0;
}
'''


def build_and_run(source, extra, directory, arguments=()):
    probe = Path(directory) / "probe.m"
    binary = probe.with_suffix("")
    probe.write_text(source)
    subprocess.run(["xcrun", "clang", "-Wno-deprecated-declarations", "-framework", "Foundation",
                    *extra, str(probe), "-o", str(binary)], check=True)
    return subprocess.check_output([binary, *arguments], text=True, timeout=60).splitlines()


def run_filter(*cases):
    source = Path(os.environ.get("ATLANTIS_URL_FILTER_TEST_SOURCE", FILTER)).read_text()
    method = re.search(r"^- \(void\) filterOutput:.*?^}", source, re.M | re.S)[0]
    arguments = [part for case in cases for part in case]
    with tempfile.TemporaryDirectory(prefix="atlantis-url-filter.") as temp:
        return build_and_run(FILTER_PROBE.replace("METHOD", method), [], temp, arguments)


class URLShorteningTests(unittest.TestCase):
    def test_helper_accepts_only_tinyurl_https_replies(self):
        with tempfile.TemporaryDirectory(prefix="atlantis-url-shortener.") as temp:
            lines = build_and_run(HELPER_PROBE, ["-I", str(ROOT / "Misc"), str(ROOT / "Misc/RDURLShortener.m")], temp)
        self.assertEqual(lines[:7], [
            "ok https://tinyurl.com/abc123 prompt",
            "http nil prompt",
            "html nil prompt",
            "other nil prompt",
            "empty nil prompt",
            "error nil prompt",
            "hang nil prompt",
        ])
        self.assertTrue(lines[7].startswith("request https://tinyurl.com/api-create.php?url=https%3A%2F%2F"), lines[7])
        self.assertEqual(lines[8], "legacy-escaping 1")

    def test_filter_shortens_only_web_addresses_and_keeps_text_on_failure(self):
        lines = run_filter(
            ("ok", "say see https://example.org/a/long/path now"),
            ("fail", "say see https://example.org/a/long/path now"),
            ("ok", "&cmd me=$foo://bar/baz/qux/long/enough *"),
            ("ok", "go www.example.org/long/path/here ok"),
            ("ok", "say http://a.example/x short"),
        )
        self.assertEqual(lines, [
            "say see https://tinyurl.com/abc123 now | https://example.org/a/long/path",
            "say see https://example.org/a/long/path now | https://example.org/a/long/path",
            "&cmd me=$foo://bar/baz/qux/long/enough * | -",
            "go https://tinyurl.com/abc123 ok | http://www.example.org/long/path/here",
            "say http://a.example/x short | -",
        ])

    def test_filter_keeps_the_last_character_at_the_end_of_a_command(self):
        lines = run_filter(
            ("ok", "say see https://example.org/a/long/path"),
            ("ok", "say https://example.org/a/long/path)"),
            ("ok", "say https://example.org/a/long/path."),
            ("ok", "say https://example.org/a/long/path!?"),
            ("fail", "say see https://example.org/a/long/path"),
        )
        self.assertEqual(lines, [
            "say see https://tinyurl.com/abc123 | https://example.org/a/long/path",
            "say https://tinyurl.com/abc123) | https://example.org/a/long/path",
            "say https://tinyurl.com/abc123. | https://example.org/a/long/path",
            "say https://tinyurl.com/abc123!? | https://example.org/a/long/path",
            "say see https://example.org/a/long/path | https://example.org/a/long/path",
        ])


if __name__ == "__main__":
    unittest.main()
