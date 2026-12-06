"""Check the Carbon hotkey registration and dispatch signature."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]
CENTER = ROOT / "Support/PTHotKeysLib/PTHotKeyCenter.m"


class HotkeySignatureTests(unittest.TestCase):
    def test_registration_and_dispatch_use_the_same_four_bytes(self):
        source = CENTER.read_text()
        declaration = re.search(r"^static const OSType .*;$", source, re.M)
        registration = re.search(r"hotKeyID\.signature = [^;]+;", source)[0]
        validation = re.search(r'NSAssert\(\s*(hotKeyID\.signature == .*), @"Invalid hot key id"', source)[1]
        probe = f'''
#import <Carbon/Carbon.h>
#include <assert.h>
#include <string.h>

{declaration[0] if declaration else ""}

static Boolean accepts(EventHotKeyID hotKeyID) {{
    return {validation};
}}

int main(void) {{
    EventHotKeyID hotKeyID = {{0}};
    {registration}
    UInt32 bigEndian = CFSwapInt32HostToBig(hotKeyID.signature);
    assert(memcmp(&bigEndian, "PTHk", 4) == 0);
    assert(accepts(hotKeyID));
    const UInt32 invalid[] = {{0, 0x5054484b, 0x6b485450, 0xffffffff}};
    for (size_t i = 0; i < sizeof(invalid) / sizeof(invalid[0]); i++) {{
        hotKeyID.signature = invalid[i];
        assert(!accepts(hotKeyID));
    }}
    return 0;
}}
'''
        with tempfile.TemporaryDirectory(prefix="atlantis-hotkey-signature-") as directory:
            path = Path(directory) / "probe.c"
            path.write_text(probe)
            executable = path.with_suffix("")
            subprocess.run(
                ["xcrun", "clang", "-arch", "arm64", "-arch", "x86_64",
                 "-Wno-deprecated-declarations", "-framework", "Carbon",
                 "-framework", "CoreServices", "-framework", "CoreFoundation",
                 str(path), "-o", str(executable)],
                check=True,
            )
            subprocess.run([str(executable)], check=True)
