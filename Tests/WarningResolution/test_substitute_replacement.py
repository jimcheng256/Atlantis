"""Characterize regex substitution with a matching register and an unset replacement."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[2] / "Event System/Actions/Action-Substitute.m"

FIXTURE = r'''
#import <Foundation/Foundation.h>
@interface NSString (ExpandProbe)
- (NSString *)expandWithDataIn:(NSDictionary *)data;
@end
@implementation NSString (ExpandProbe)
- (NSString *)expandWithDataIn:(NSDictionary *)data { return self; }
@end
@interface OGRegularExpressionMatch : NSObject
- (NSRange)rangeOfSubstringAtIndex:(NSUInteger)index;
@end
@implementation OGRegularExpressionMatch
- (NSRange)rangeOfSubstringAtIndex:(NSUInteger)index { return NSMakeRange(0, 3); }
@end
@interface AtlantisState : NSObject
@property (nonatomic, strong) NSMutableAttributedString *stringData;
- (id)extraDataForKey:(NSString *)key;
- (NSDictionary *)data;
@end
@implementation AtlantisState
- (id)extraDataForKey:(NSString *)key
{
    return [key isEqualToString:@"RDRegexpMatchInternalData"] ? [OGRegularExpressionMatch new] : nil;
}
- (NSDictionary *)data { return @{}; }
@end
@interface Probe : NSObject {
@public
    NSString *_rdReplaceWith;
    int _rdRegister;
}
- (BOOL)executeForState:(AtlantisState *)state;
@end
@implementation Probe
- (NSString *)replacement { return _rdReplaceWith; }
- (void)warnAboutConfiguration:(NSString *)message forState:(AtlantisState *)state { puts("warned"); }
'''

DRIVER = r'''
@end

int main(int argc, char **argv)
{
    @autoreleasepool {
        Probe *probe = [Probe new];
        if (argc > 1)
            probe->_rdReplaceWith = [NSString stringWithUTF8String:argv[1]];

        AtlantisState *state = [AtlantisState new];
        state.stringData = [[NSMutableAttributedString alloc] initWithString:@"old text"];
        @try {
            [probe executeForState:state];
            puts(state.stringData.string.UTF8String);
        } @catch (NSException *exception) {
            fprintf(stderr, "%s\n", exception.name.UTF8String);
            return 1;
        }
    }
}
'''


class SubstituteReplacementTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        method = re.search(r"^- \(BOOL\) executeForState:.*?^}", SOURCE.read_text(), re.M | re.S)
        if method is None:
            raise ValueError("Expected the production substitution method")
        build = tempfile.TemporaryDirectory(prefix="atlantis-substitute-replacement.")
        cls.addClassCleanup(build.cleanup)
        source = Path(build.name) / "probe.m"
        source.write_text(FIXTURE + method[0] + DRIVER)
        cls.executable = source.with_suffix("")
        subprocess.run(["xcrun", "clang", "-fobjc-arc", "-framework", "Foundation",
                        str(source), "-o", str(cls.executable)], check=True)

    def test_unset_replacement_warns_and_keeps_the_text(self):
        self.assertEqual(subprocess.check_output([self.executable], text=True), "warned\nold text\n")

    def test_explicit_empty_replacement_deletes_matched_text(self):
        self.assertEqual(subprocess.check_output([self.executable, ""], text=True), " text\n")

    def test_populated_replacement_updates_matched_text(self):
        self.assertEqual(subprocess.check_output([self.executable, "new"], text=True), "new text\n")


if __name__ == "__main__":
    unittest.main()
