"""Verify the Event Editor borrows its delegate and builds the pickers' menus."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


EDITOR = Path(__file__).resolve().parents[2] / "Event Configuration Kit" / "EventEditor"
PROBE = r'''
#import <Foundation/Foundation.h>

@interface BaseAction : NSObject
@end
@interface BaseCondition : NSObject
@end
@protocol EventEditorDelegate <NSObject>
- (NSArray *)actions;
- (NSArray *)conditions;
@end
@interface NSObject (LegacyPickerSelectors)
- (NSArray *)actions;
- (NSArray *)conditions;
@end

@interface Picker : NSObject
+ (instancetype)sharedPanel;
- (NSArray *)menuForActions:(NSArray *)actions withTarget:(id)target;
- (NSArray *)menuForConditions:(NSArray *)conditions withTarget:(id)target;
@end
@implementation Picker
+ (instancetype)sharedPanel { return [[[self alloc] init] autorelease]; }
- (NSArray *)menuForActions:(NSArray *)actions withTarget:(id)target { return [actions copy]; }
- (NSArray *)menuForConditions:(NSArray *)conditions withTarget:(id)target { return [conditions copy]; }
@end
@compatibility_alias ActionPicker Picker;
@compatibility_alias ConditionPicker Picker;

typedef NSArray NSMenu;
@interface Segments : NSObject
@property (retain) NSArray *menu;
- (void)setMenu:(NSArray *)menu forSegment:(NSInteger)segment;
@end
@implementation Segments
- (void)setMenu:(NSArray *)menu forSegment:(NSInteger)segment { self.menu = menu; }
- (void)dealloc {
    [_menu release];
    [super dealloc];
}
@end

@interface EditorProbe : NSObject {
@public
    DELEGATE_IVAR
    Segments *_rdAddActionButton;
    Segments *_rdAddConditionButton;
}
@end
@implementation EditorProbe
DELEGATE_METHODS
@end

@interface Owner : NSObject <EventEditorDelegate>
@end
@implementation Owner
- (NSArray *)actions { return @[@"action"]; }
- (NSArray *)conditions { return @[@"condition"]; }
@end

int main(void) {
    @autoreleasepool {
        EditorProbe *editor = [[EditorProbe alloc] init];
        editor->_rdAddActionButton = [[[Segments alloc] init] autorelease];
        editor->_rdAddConditionButton = [[[Segments alloc] init] autorelease];

        @autoreleasepool {
            Owner *owner = [[Owner alloc] init];
            [editor setDelegate:owner];
            printf("attached %d\n", [editor delegate] == owner);
            printf("menus %s %s\n", [editor->_rdAddActionButton.menu.firstObject UTF8String],
                   [editor->_rdAddConditionButton.menu.firstObject UTF8String]);
            [owner release];
        }

        printf("cleared on release %d\n", [editor delegate] == nil);
        [editor setDelegate:nil];
        printf("menus cleared on detach %d\n",
               !editor->_rdAddActionButton.menu && !editor->_rdAddConditionButton.menu);
        [editor release];
    }
}
'''


class EventEditorDelegateOwnershipTests(unittest.TestCase):
    def test_delegate_expires_and_picker_menus_remain_available_while_attached(self):
        source = EDITOR.with_suffix(".m").read_text()
        header = EDITOR.with_suffix(".h").read_text()
        ivar = re.search(r"^\s*(?:__weak )?id(?:<EventEditorDelegate>)?\s+_rdDelegate;", source + header, re.M)[0]
        methods = re.search(
            r"^- \(void\) setDelegate:[^\n]+\n\{.*?^- \(id[^\n]+\n\{.*?^}", source, re.M | re.S
        )[0]
        with tempfile.TemporaryDirectory(prefix="atlantis-event-delegate.") as temp:
            path = Path(temp) / "probe.m"
            path.write_text(PROBE.replace("DELEGATE_IVAR", ivar).replace("DELEGATE_METHODS", methods))
            binary = path.with_suffix("")
            subprocess.run(
                ["xcrun", "clang", "-fobjc-weak", "-framework", "Foundation", str(path), "-o", str(binary)],
                check=True,
            )
            lines = subprocess.check_output([binary], text=True).splitlines()
        self.assertEqual(lines, [
            "attached 1",
            "menus action condition",
            "cleared on release 1",
            "menus cleared on detach 1",
        ])


if __name__ == "__main__":
    unittest.main()
