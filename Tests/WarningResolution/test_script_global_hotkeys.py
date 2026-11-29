"""Probe script hotkey ownership using the production action and controller methods."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]
FIXTURE = r'''
#import <Foundation/Foundation.h>
#import "PTHotKey.h"
#include <assert.h>
#include <string.h>

static PTHotKey *active;
static unsigned attempts;
static unsigned removals;

@interface PTHotKeyCenter : NSObject
+ (id)sharedCenter;
- (BOOL)registerHotKey:(PTHotKey *)key;
- (void)unregisterHotKey:(PTHotKey *)key;
@end

@implementation PTHotKeyCenter
+ (id)sharedCenter { return [[[self alloc] init] autorelease]; }
- (BOOL)registerHotKey:(PTHotKey *)key {
    ++attempts;
    assert(key.name.length && key.keyCombo && key.target && key.action == @selector(execute:));
    if (active) {
        assert([[key keyCombo] isEqual:[active keyCombo]]);
        assert(![key.name isEqualToString:active.name]);
        return NO;
    }
    active = [key retain];
    return YES;
}
- (void)unregisterHotKey:(PTHotKey *)key {
    assert(key == active);
    [active release];
    active = nil;
    ++removals;
}
@end

ACTION_INTERFACE
@implementation ScriptEventAction
- (void)execute:(id)sender {}
ACTION_METHODS
@end

@interface Controller : NSObject {
@public
    NSMutableArray *_rdScriptedEvents;
}
@end
@implementation Controller
CONTROLLER_METHOD
@end

int main(int argc, char **argv) {
    @autoreleasepool {
        Controller *controller = [Controller new];
        NSMutableArray *events = [NSMutableArray new];
        controller->_rdScriptedEvents = events;
        BOOL global = strcmp(argv[1], "local") != 0;
        [controller addScriptHotkey:100 modifiers:256 globally:global forFunction:@"first" inLanguage:@"Lua" withWorld:@""];
        assert(events.count == 1);
        if (!global) {
            assert(attempts == 0 && !active);
        } else {
            assert(attempts == 1 && active && active.target == events.firstObject);
            NSString *firstName = [active.name copy];
            [controller addScriptHotkey:100 modifiers:256 globally:YES forFunction:@"conflict" inLanguage:@"Lua" withWorld:@""];
            assert(attempts == 2 && removals == 0 && events.count == 1);
            assert([active.name isEqualToString:firstName]);
            [controller addScriptHotkey:-1 modifiers:256 globally:YES forFunction:@"invalid" inLanguage:@"Lua" withWorld:@""];
            assert(attempts == 2 && events.count == 1);
            [events.firstObject disable];
            [events.firstObject disable];
            [events removeAllObjects];
            assert(removals == 1 && !active);
            [controller addScriptHotkey:100 modifiers:256 globally:YES forFunction:@"retry" inLanguage:@"Lua" withWorld:@""];
            assert(attempts == 3 && active && ![active.name isEqualToString:firstName]);
            [events removeAllObjects];
            assert(removals == 2 && !active);
            [firstName release];
        }
        [events release];
        [controller release];
    }
}
'''


def method(source, signature):
    return re.search(rf"^- \([^\n]+\) {signature}[^\n]*\n\{{.*?^}}", source, re.M | re.S)[0]


class ScriptGlobalHotkeyTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        temp = tempfile.TemporaryDirectory(prefix="atlantis-script-hotkeys.")
        cls.addClassCleanup(temp.cleanup)
        probe = Path(temp.name) / "probe.m"
        implementation = (ROOT / "Scripting/ScriptEventAction.m").read_text()
        header = (ROOT / "Scripting/ScriptEventAction.h").read_text()
        interface = header[header.index("@interface"):header.index("}\n") + 1]
        interface += "\n- (void)disable;\n@end"
        controller = (ROOT / "Core/RDAtlantisMainController.m").read_text()
        probe.write_text(FIXTURE.replace("ACTION_INTERFACE", interface)
                         .replace("ACTION_METHODS", "\n".join(method(implementation, name)
                                                              for name in ("initForHotkey:", "disable", "dealloc")))
                         .replace("CONTROLLER_METHOD", method(controller, "addScriptHotkey:")))
        cls.binary = probe.with_suffix("")
        hotkeys = ROOT / "Support/PTHotKeysLib"
        subprocess.run(
            ["xcrun", "clang", "-framework", "AppKit", "-framework", "Carbon",
             "-I", str(hotkeys), str(probe), str(hotkeys / "PTKeyCombo.m"),
             str(hotkeys / "PTHotKey.m"), "-o", str(cls.binary)], check=True
        )

    def test_local_hotkey_bypasses_global_registration(self):
        subprocess.run([self.binary, "local"], check=True)

    def test_global_hotkey_conflict_disable_retry_and_deallocation(self):
        subprocess.run([self.binary, "global"], check=True, cwd=self.binary.parent)
