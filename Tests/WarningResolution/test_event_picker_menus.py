"""Verify that the production pickers construct the event editor's menus."""

from pathlib import Path
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]
EVENT_SYSTEM = ROOT / "Event System"
PROBE = r'''
#import "ActionPicker.h"
#import "ConditionPicker.h"

@interface FirstChoice : NSObject
@end
@implementation FirstChoice
+ (NSString *)actionName { return @"First action"; }
+ (NSString *)conditionName { return @"First condition"; }
@end

@interface SecondChoice : NSObject
@end
@implementation SecondChoice
+ (NSString *)actionName { return @"Second action"; }
+ (NSString *)conditionName { return @"Second condition"; }
@end

static void checkMenu(NSMenu *menu, NSArray *choices, NSArray<NSString *> *titles,
                      SEL action, id target) {
    NSCAssert(menu.numberOfItems == choices.count, @"One item per choice");
    for (NSInteger index = 0; index < menu.numberOfItems; index++) {
        NSMenuItem *item = [menu itemAtIndex:index];
        NSCAssert([item.title isEqualToString:titles[index]], @"Picker title and order");
        NSCAssert(item.representedObject == choices[index], @"Picker class");
        NSCAssert(item.target == target && item.action == action, @"Picker dispatch");
    }
    [menu release];
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSArray *choices = @[[FirstChoice class], [SecondChoice class]];
        NSObject *target = [[[NSObject alloc] init] autorelease];
        ActionPicker *actions = [ActionPicker sharedPanel];
        ConditionPicker *conditions = [ConditionPicker sharedPanel];
        checkMenu([actions menuForActions:choices withTarget:target], choices,
                  (@[@"First action", @"Second action"]), @selector(addAction:), target);
        checkMenu([conditions menuForConditions:choices withTarget:target], choices,
                  (@[@"First condition", @"Second condition"]), @selector(addCondition:), target);
        checkMenu([actions menuForActions:@[] withTarget:target], @[], @[], @selector(addAction:), target);
        checkMenu([conditions menuForConditions:@[] withTarget:target], @[], @[], @selector(addCondition:), target);
    }
}
'''


class EventPickerMenuTests(unittest.TestCase):
    def test_menus_preserve_choice_order_and_dispatch(self):
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory) / "probe.m"
            executable = Path(directory) / "probe"
            source.write_text(PROBE)
            subprocess.run([
                "xcrun", "clang", "-framework", "AppKit",
                "-I", str(EVENT_SYSTEM), "-I", str(ROOT / "Event Configuration Kit"),
                str(source), str(EVENT_SYSTEM / "ActionPicker.m"),
                str(EVENT_SYSTEM / "ConditionPicker.m"), "-o", str(executable),
            ], check=True)
            subprocess.run([executable], check=True)


if __name__ == "__main__":
    unittest.main()
