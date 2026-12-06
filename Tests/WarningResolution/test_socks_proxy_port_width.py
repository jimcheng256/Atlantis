"""Verify SOCKS port settings preserve the defaults value when boxed."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[2] / "Worlds/RDAtlantisWorldInstance.m"
PROBE = r'''
#import <Foundation/Foundation.h>

@interface StreamProbe : NSObject
@property (retain) NSDictionary *settings;
@end

@implementation StreamProbe
- (BOOL)setProperty:(id)value forKey:(NSStreamPropertyKey)key {
    if (![key isEqualToString:NSStreamSOCKSProxyConfigurationKey])
        return NO;
    self.settings = value;
    return YES;
}
- (void)dealloc {
    [_settings release];
    [super dealloc];
}
@end

static NSUserDefaults *defaults;
static NSUserDefaults *RDAtlantisDefaults(void) { return defaults; }

static void printSettings(NSInteger proxyType) {
    StreamProbe *_rdInputStream = [[StreamProbe alloc] init];
    StreamProbe *_rdOutputStream = [[StreamProbe alloc] init];
    SOCKS_SETUP
    NSDictionary *settings = _rdInputStream.settings;
    NSCAssert(settings == _rdOutputStream.settings, @"Stream settings must match");
    if (settings) {
        NSString *version = proxyType == 1 ? NSStreamSOCKSProxyVersion4 : NSStreamSOCKSProxyVersion5;
        NSCAssert([settings[NSStreamSOCKSProxyVersionKey] isEqual:version], @"Unexpected SOCKS version");
        printf("%ld %lld\n", (long)proxyType,
               [settings[NSStreamSOCKSProxyPortKey] longLongValue]);
    } else {
        puts("unset");
    }
    [_rdInputStream release];
    [_rdOutputStream release];
}

int main(void) {
    @autoreleasepool {
        NSString *suite = [@"Atlantis.SOCKSPort." stringByAppendingString:NSUUID.UUID.UUIDString];
        defaults = [[NSUserDefaults alloc] initWithSuiteName:suite];
        [defaults setObject:@"localhost" forKey:@"atlantis.network.proxyHost"];
        for (NSNumber *port in @[@0, @1, @1080, @65535, @4294968376LL, @(-4294966216LL)]) {
            [defaults setInteger:port.integerValue forKey:@"atlantis.network.proxyPort"];
            printSettings(1);
            printSettings(2);
        }
        [defaults removePersistentDomainForName:suite];
        [defaults release];
    }
}
'''


class SOCKSProxyPortWidthTests(unittest.TestCase):
    def test_socks_settings_port_values(self):
        setup = re.search(
            r"^    if \(\(proxyType == 1\) \|\| \(proxyType == 2\)\) \{.*?^    }",
            SOURCE.read_text(),
            re.M | re.S,
        )[0]
        with tempfile.TemporaryDirectory(prefix="atlantis-socks-port.") as temp:
            path = Path(temp) / "probe.m"
            path.write_text(PROBE.replace("SOCKS_SETUP", setup))
            binary = path.with_suffix("")
            subprocess.run(
                ["xcrun", "clang", "-framework", "Foundation", str(path), "-o", str(binary)],
                check=True,
            )
            lines = subprocess.check_output([binary], text=True).splitlines()
        self.assertEqual(lines, [
            "unset", "unset",
            "1 1", "2 1",
            "1 1080", "2 1080",
            "1 65535", "2 65535",
            "1 4294968376", "2 4294968376",
            "1 -4294966216", "2 -4294966216",
        ])


if __name__ == "__main__":
    unittest.main()
