"""Exercise variable lookup, length limits, and date expansion."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[2] / "Extensions/NSStringExtensions.m"
PROBE = r'''
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
@interface RDAtlantisMainController : NSObject
+ (id)controller;
- (id)tempStateVarForKey:(NSString *)key;
@end
@implementation RDAtlantisMainController
+ (id)controller { return [[[self alloc] init] autorelease]; }
- (id)tempStateVarForKey:(NSString *)key {
    return @{@"x": @"temporary", @"four": @"four-value", @"longer": @"explicit"}[key];
}
@end
@implementation NSString (ExpansionProbe)
METHOD
@end

static const NSUInteger wideOffset = 4294967296ULL;

@interface WideTemplate : NSObject
@end

@implementation WideTemplate
- (NSUInteger)length { return wideOffset + 11; }
- (NSRange)rangeOfString:(NSString *)needle options:(NSStringCompareOptions)options range:(NSRange)range {
    if ([needle isEqual:@"}"])
        return NSMakeRange(wideOffset + 9, 1);
    return range.location == 0 ? NSMakeRange(wideOffset, 2) : NSMakeRange(NSNotFound, 0);
}
- (NSRange)rangeOfCharacterFromSet:(NSCharacterSet *)set options:(NSStringCompareOptions)options range:(NSRange)range {
    return NSMakeRange(wideOffset + 7, 1);
}
- (unichar)characterAtIndex:(NSUInteger)index { return ':'; }
- (NSString *)substringWithRange:(NSRange)range {
    if (NSEqualRanges(range, NSMakeRange(0, wideOffset)))
        return @"prefix ";
    if (NSEqualRanges(range, NSMakeRange(wideOffset + 2, 5)))
        return @"value";
    if (NSEqualRanges(range, NSMakeRange(wideOffset + 8, 1)))
        return @"1";
    if (NSEqualRanges(range, NSMakeRange(wideOffset + 10, 1)))
        return @"!";
    return @"unexpected range";
}
@end

int main(void) {
    @autoreleasepool {
        for (NSString *input in @[@"%{x}", @"%{four}", @"%{temp.x}", @"%{temp.longer}",
                                  @"%{longer}", @"%{z}", @"%{}", @"%{temp.z}"]) {
            puts([input expandWithDataIn:@{}].UTF8String);
        }
        puts([@"%{x}" expandWithDataIn:@{@"x": @"event data"}].UTF8String);
        for (NSString *input in @[@"%{value:-1}", @"%{value:-2147483648}", @"%{value:0}", @"%{value:3}"]) {
            puts([input expandWithDataIn:@{@"value": @"abcdef"}].UTF8String);
        }
        NSDictionary *unicode = @{@"emoji": @"😀x", @"accent": @"e\u0301x",
                                  @"flag": @"🇨🇦x", @"joined": @"👩‍💻x"};
        for (NSString *input in @[@"%{emoji:1}", @"%{accent:1}", @"%{flag:1}",
                                  @"%{joined:1}", @"%{joined:2}"]) {
            puts([input expandWithDataIn:unicode].UTF8String ?: "invalid UTF-8");
        }
        SEL selector = @selector(expandWithDataIn:);
        Method method = class_getInstanceMethod([NSString class], selector);
        class_addMethod([WideTemplate class], selector, method_getImplementation(method), method_getTypeEncoding(method));
        WideTemplate *wide = [[[WideTemplate alloc] init] autorelease];
        puts([(id)wide expandWithDataIn:@{@"value": @"😀x"}].UTF8String);
    }
}
'''

DATE_PROBE = r'''
#import <Foundation/Foundation.h>
#import <objc/runtime.h>

@interface RDAtlantisMainController : NSObject
+ (id)controller;
- (id)tempStateVarForKey:(NSString *)key;
@end
@implementation RDAtlantisMainController
+ (id)controller { return nil; }
- (id)tempStateVarForKey:(NSString *)key { return nil; }
@end

@implementation NSString (ExpansionProbe)
METHOD
@end

static NSTimeInterval timestamp;

static id fixedDate(id dateClass, SEL selector) {
    return [[[dateClass alloc] initWithTimeIntervalSince1970:timestamp] autorelease];
}

int main(void) {
    @autoreleasepool {
        method_setImplementation(class_getClassMethod([NSDate class], @selector(date)), (IMP)fixedDate);
        method_setImplementation(class_getClassMethod([NSCalendarDate class], @selector(calendarDate)), (IMP)fixedDate);

        NSString *input = @"%{datetime.year}|%{datetime.month}|%{datetime.day}|"
                           "%{datetime.hour}|%{datetime.minute}|%{datetime.second}|"
                           "%{datetime.weekday}|%{datetime.weekdayshort}|%{datetime.monthname}|"
                           "%{datetime.monthnameshort}|%{datetime.date}|%{datetime.time}";
        timestamp = 1577669045; // 2019-12-30 01:24:05 UTC, in ISO week-year 2020.
        [NSTimeZone setDefaultTimeZone:[NSTimeZone timeZoneForSecondsFromGMT:0]];
        puts([input expandWithDataIn:@{}].UTF8String);
        [NSTimeZone setDefaultTimeZone:[NSTimeZone timeZoneWithName:@"America/Denver"]];
        puts([input expandWithDataIn:@{}].UTF8String);

        timestamp = 1725263106; // 2024-09-02 07:45:06 UTC, during Denver daylight time.
        puts([input expandWithDataIn:@{}].UTF8String);
        puts([@"%{datetime.date:4}|%{datetime.unknown}|%{datetime.year}"
              expandWithDataIn:@{@"datetime.year": @"supplied"}].UTF8String);
    }
}
'''


class ExpansionShortVariablesTests(unittest.TestCase):
    def run_probe(self, probe, *arguments):
        method = re.search(r"^- \(NSString \*\) expandWithDataIn:.*?^}",
                           SOURCE.read_text(), re.M | re.S)[0]
        with tempfile.TemporaryDirectory(prefix="atlantis-expansion.") as temp:
            path = Path(temp) / "probe.m"
            path.write_text(probe.replace("METHOD", method))
            binary = path.with_suffix("")
            subprocess.run(["xcrun", "clang", "-Wno-deprecated-declarations", "-framework", "Foundation",
                            str(path), "-o", str(binary)],
                           check=True)
            return subprocess.run([binary, *arguments], capture_output=True, text=True, check=True)

    def test_lookup_and_length_limits(self):
        result = self.run_probe(PROBE)
        lines = result.stdout.splitlines()
        self.assertEqual(
            [line.split("Atlantis warning: ", 1)[1] for line in result.stderr.splitlines()
             if "Atlantis warning: " in line],
            ["Variable 'x' was not found in the supplied data. Using 'temp.x'.",
             "Variable 'four' was not found in the supplied data. Using 'temp.four'.",
             "Negative length limit '-1' for variable 'value'. Truncation is disabled.",
             "Negative length limit '-2147483648' for variable 'value'. Truncation is disabled."],
        )
        self.assertEqual(lines, ["temporary", "four-value", "temporary", "explicit",
                                 "<Unknown Variable: 'longer'>", "<Unknown Variable: 'z'>",
                                 "<Unknown Variable: ''>", "<Unknown Variable: 'temp.z'>", "event data",
                                 "abcdef", "abcdef", "abcdef", "abc...",
                                 "😀...", "e\u0301...", "🇨🇦...", "👩‍💻...", "👩‍💻x",
                                 "prefix 😀...!"])

    def test_date_expansion_formats_and_time_zones(self):
        result = self.run_probe(DATE_PROBE, "-AppleLocale", "fr_FR")
        self.assertEqual(result.stdout.splitlines(), [
            "2019|12|30|01|24|05|Monday|Mon|December|Dec|2019-12-30|01.24.05",
            "2019|12|29|18|24|05|Sunday|Sun|December|Dec|2019-12-29|18.24.05",
            "2024|09|02|01|45|06|Monday|Mon|September|Sep|2024-09-02|01.45.06",
            "2024...|<Unknown Variable: 'datetime.unknown'>|supplied",
        ])


if __name__ == "__main__":
    unittest.main()
