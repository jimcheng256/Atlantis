"""Verify both world connection paths read the full stored proxy selector."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[2] / "Worlds/RDAtlantisWorldInstance.m"
PROBE = r'''
#import <Foundation/Foundation.h>
static NSUserDefaults *defaults;
static NSUserDefaults *RDAtlantisDefaults(void) { return defaults; }
static BOOL combinesWithHTTPAtSetup(void) {
    SETUP
    return proxyType == 3 || proxyType == 4;
}
static BOOL sendsHTTPConnectAtOpen(void) {
    OPEN
    return proxyType == 3 || proxyType == 4;
}
int main(void) {
    @autoreleasepool {
        NSString *suite = [@"Atlantis.ProxyTypeProbe." stringByAppendingString:NSUUID.UUID.UUIDString];
        defaults = [[NSUserDefaults alloc] initWithSuiteName:suite];
        for (NSNumber *value in @[@0, @1, @2, @3, @4, @4294967299LL, @(-4294967292LL)]) {
            [defaults setInteger:value.integerValue forKey:@"atlantis.network.proxyType"];
            printf("%d %d\n", combinesWithHTTPAtSetup(), sendsHTTPConnectAtOpen());
        }
        [defaults removePersistentDomainForName:suite];
        [defaults release];
    }
}
'''


class ProxyTypeWidthTests(unittest.TestCase):
    def test_http_modes_and_wide_preferences(self):
        setup, opened = re.findall(
            r'(?:int|NSInteger) proxyType = \[RDAtlantisDefaults\(\) integerForKey:@"atlantis.network.proxyType"\];',
            SOURCE.read_text(),
        )
        with tempfile.TemporaryDirectory(prefix="atlantis-proxy-types.") as temp:
            path = Path(temp) / "probe.m"
            path.write_text(PROBE.replace("SETUP", setup).replace("OPEN", opened))
            binary = path.with_suffix("")
            subprocess.run(
                ["xcrun", "clang", "-framework", "Foundation", str(path), "-o", str(binary)],
                check=True,
            )
            lines = subprocess.check_output([binary], text=True).splitlines()
        self.assertEqual(lines, ["0 0", "0 0", "0 0", "1 1", "1 1", "0 0", "0 0"])


if __name__ == "__main__":
    unittest.main()
