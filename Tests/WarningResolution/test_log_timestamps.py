"""Compare the shared log clock format with the legacy output."""

from pathlib import Path
import os
import re
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2] / "Log System"
PROBE = r'''
#import <Foundation/Foundation.h>

@interface RDLogType : NSObject
- (NSString *)plainLineForTimestamp:(NSDate *)timestamp;
- (NSString *)formattedPrefixForTimestamp:(NSDate *)timestamp;
- (NSString *)htmlPrefixForTimestamp:(NSDate *)timestamp;
@end

@implementation RDLogType
FORMATTER

- (NSString *)plainLineForTimestamp:(NSDate *)timestamp {
    NSString *realString = @"line";
    PLAIN
}

- (NSString *)formattedPrefixForTimestamp:(NSDate *)timestamp {
    NSMutableString *newString = [NSMutableString string];
    FORMATTED
    return newString;
}

- (NSString *)htmlPrefixForTimestamp:(NSDate *)timestamp {
    NSMutableString *result = [NSMutableString stringWithString:@"<span class='timestamp'>"];
    HTML
    return result;
}
@end

int main(void) {
    @autoreleasepool {
        RDLogType *log = [[RDLogType alloc] init];
        NSArray *zones = @[@"UTC", @"America/Denver", @"Asia/Kathmandu"];
        NSArray *seconds = @[@0, @59, @1700000000, @1710061199, @1710061200, @1730620799, @1730620800];
        for (NSString *zone in zones) {
            [NSTimeZone setDefaultTimeZone:[NSTimeZone timeZoneWithName:zone]];
            for (NSNumber *value in seconds) {
                NSDate *date = [NSDate dateWithTimeIntervalSince1970:[value doubleValue]];
                NSString *legacy = [date descriptionWithCalendarFormat:@"%H:%M:%S" timeZone:nil locale:nil];
                NSArray *expected = @[[NSString stringWithFormat:@"[%@] line\n", legacy],
                                      [NSString stringWithFormat:@"[%@] ", legacy],
                                      [NSString stringWithFormat:@"<span class='timestamp'>[%@] </span>", legacy]];
                NSArray *actual = @[[log plainLineForTimestamp:date],
                                    [log formattedPrefixForTimestamp:date],
                                    [log htmlPrefixForTimestamp:date]];
                if (![actual isEqualToArray:expected]) {
                    NSLog(@"%@ at %@: expected %@, got %@", zone, value, expected, actual);
                    return 1;
                }
            }
        }
        [log release];
        return 0;
    }
}
'''


class LogTimestampTests(unittest.TestCase):
    def test_log_clock_matches_legacy_time_zone_and_format(self):
        log_sources = Path(os.environ.get("ATLANTIS_LOG_TIMESTAMP_TEST_SOURCES", ROOT))
        source = (log_sources / "RDLogType.m").read_text()
        plain = (log_sources / "RDPlainText.m").read_text()
        formatted = (log_sources / "RDFormattedText.m").read_text()
        html = (log_sources / "RDHTMLLog.m").read_text()
        formatter = re.search(r"^- \(NSString \*\)timeStringForLogTimestamp:.*?^}", source, re.M | re.S)
        fragments = {
            "FORMATTER": formatter[0] if formatter else "",
            "PLAIN": re.search(r'\[self writeStringToFile:(\[NSString stringWithFormat:@"\[%@\] .*?\])\];', plain, re.S)[1],
            "FORMATTED": re.search(r"\[newString append(?:Format|String):[^;]+timestamp\b[^;]+;", formatted)[0],
            "HTML": re.search(r"\[result appendFormat:@\"[^\"]+</span>\",\s*\[(?:timestamp|self timeStringForLogTimestamp:timestamp)\b[^;]+;", html)[0],
        }
        code = PROBE
        for marker, fragment in fragments.items():
            code = code.replace(marker, "return " + fragment + ";" if marker == "PLAIN" else fragment)
        with tempfile.TemporaryDirectory(prefix="atlantis-log-timestamps-") as temp:
            probe = Path(temp) / "probe.m"
            binary = probe.with_suffix("")
            probe.write_text(code)
            subprocess.run(
                ["xcrun", "clang", "-Wno-deprecated-declarations", "-framework", "Foundation",
                 str(probe), "-o", str(binary)], check=True,
            )
            subprocess.run([str(binary)], check=True)
