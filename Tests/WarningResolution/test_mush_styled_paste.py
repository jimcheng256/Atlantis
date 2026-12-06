"""Exercise the production MUSH text view with an isolated pasteboard.

Styled text pastes from the current keyed type and from legacy `RDTextType`
data, which Lemuria's output view and older Atlantis builds still write.
Malformed styled data falls back to the plain-text copy.
"""

from pathlib import Path
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]
PROBE = r'''
#import <AppKit/AppKit.h>
#import <objc/runtime.h>
#import "RDMUSHTextView.h"

@interface EditDelegate : NSObject <NSTextViewDelegate>
@property BOOL rejectEdit;
@end
@implementation EditDelegate
- (BOOL)textView:(NSTextView *)view shouldChangeTextInRange:(NSRange)range
    replacementString:(NSString *)replacement {
    return !self.rejectEdit;
}
@end

static NSString *const AttributedTextType = @"net.riverdark.atlantis.attributed-text";

// Returns the decoded fixture, since some attributes compare unequal after archiving.
static NSAttributedString *writeStyled(NSPasteboard *board, NSAttributedString *styled, BOOL legacy) {
    NSString *type = legacy ? @"RDTextType" : AttributedTextType;
    [board declareTypes:@[type, NSPasteboardTypeString] owner:nil];
    NSCAssert([board setString:@"plain fallback" forType:NSPasteboardTypeString], @"Plain text write");
    NSData *archive = legacy ? [NSArchiver archivedDataWithRootObject:styled]
        : [NSKeyedArchiver archivedDataWithRootObject:styled requiringSecureCoding:NO error:NULL];
    NSCAssert([board setData:archive forType:type], @"Styled text write");
    if (legacy)
        return [NSUnarchiver unarchiveObjectWithData:archive];
    NSKeyedUnarchiver *decoder = [[[NSKeyedUnarchiver alloc] initForReadingFromData:archive error:NULL] autorelease];
    decoder.requiresSecureCoding = NO;
    return [decoder decodeObjectForKey:NSKeyedArchiveRootObjectKey];
}

static void checkPaste(BOOL legacy) {
    @autoreleasepool {
        NSRect frame = NSMakeRect(0, 0, 240, 100);
        NSWindow *window = [[NSWindow alloc] initWithContentRect:frame
            styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
        window.releasedWhenClosed = NO;
        RDMUSHTextView *view = [[RDMUSHTextView alloc] initWithFrame:frame];
        window.contentView = view;
        view.richText = NO;
        view.allowsUndo = YES;
        view.string = @"left OLD right";
        view.selectedRange = NSMakeRange(5, 3);
        EditDelegate *delegate = [[[EditDelegate alloc] init] autorelease];
        view.delegate = delegate;
        [window orderFront:nil];

        NSPasteboard *board = [NSPasteboard pasteboardWithUniqueName];
        Method getter = class_getClassMethod([NSPasteboard class], @selector(generalPasteboard));
        IMP replacement = imp_implementationWithBlock(^NSPasteboard *(id receiver) { return board; });
        IMP original = method_setImplementation(getter, replacement);
        @try {
            NSDictionary *attributes = @{
                NSForegroundColorAttributeName: [NSColor redColor],
                NSUnderlineStyleAttributeName: @1
            };
            NSAttributedString *styled = [[[NSAttributedString alloc] initWithString:@"café 🦊"
                attributes:attributes] autorelease];
            NSAttributedString *decoded = writeStyled(board, styled, legacy);

            delegate.rejectEdit = YES;
            [view paste:nil];
            NSCAssert([view.string isEqualToString:@"left OLD right"], @"Respect delegate's rejection");
            NSCAssert(NSEqualRanges(view.selectedRange, NSMakeRange(5, 3)), @"Preserve rejected selection");
            delegate.rejectEdit = NO;
            [view.undoManager removeAllActions];
            [view.undoManager beginUndoGrouping];
            [view paste:nil];
            [view.undoManager endUndoGrouping];
            NSCAssert([view.string isEqualToString:@"left café 🦊 right"], @"Replace selected text");
            NSCAssert(NSEqualRanges(view.selectedRange, NSMakeRange(12, 0)), @"Advance in UTF-16 units");
            for (NSString *key in attributes) {
                id originalValue = [decoded attribute:key atIndex:0 effectiveRange:NULL];
                id pastedValue = [view.textStorage attribute:key atIndex:5 effectiveRange:NULL];
                NSCAssert([originalValue isEqual:pastedValue], @"Preserve styled attribute %@", key);
            }
            NSCAssert(view.undoManager.canUndo, @"Register undo");
            [view.undoManager undo];
            NSCAssert([view.string isEqualToString:@"left OLD right"], @"Undo restores replaced text");

            view.selectedRanges = @[[NSValue valueWithRange:NSMakeRange(0, 4)],
                                    [NSValue valueWithRange:NSMakeRange(5, 3)]];
            [view paste:nil];
            NSCAssert([view.string isEqualToString:@"café 🦊 OLD right"], @"Replace only the first selection");
            NSCAssert(NSEqualRanges(view.selectedRange, NSMakeRange(7, 0)), @"Collapse to one insertion point");

            view.string = @"left OLD right";
            [view setMarkedText:@"OLD" selectedRange:NSMakeRange(1, 0) replacementRange:NSMakeRange(5, 3)];
            NSCAssert(view.hasMarkedText, @"Simulate an input method composition");
            [view paste:nil];
            NSCAssert([view.string isEqualToString:@"left café 🦊 right"], @"Replace the marked text");
            NSCAssert(!view.hasMarkedText, @"End the composition");
        } @finally {
            method_setImplementation(getter, original);
            imp_removeBlock(replacement);
            [board releaseGlobally];
            [window close];
            [window release];
            [view release];
        }
    }
}

static void checkMalformed(void) {
    @autoreleasepool {
        NSRect frame = NSMakeRect(0, 0, 240, 100);
        RDMUSHTextView *view = [[[RDMUSHTextView alloc] initWithFrame:frame] autorelease];
        view.richText = NO;
        NSPasteboard *board = [NSPasteboard pasteboardWithUniqueName];
        Method getter = class_getClassMethod([NSPasteboard class], @selector(generalPasteboard));
        IMP replacement = imp_implementationWithBlock(^NSPasteboard *(id receiver) { return board; });
        IMP original = method_setImplementation(getter, replacement);
        @try {
            NSData *garbage = [@"not an archive" dataUsingEncoding:NSUTF8StringEncoding];
            NSData *wrongClass = [NSKeyedArchiver archivedDataWithRootObject:@"not styled"
                requiringSecureCoding:NO error:NULL];
            NSArray *cases = @[@[AttributedTextType, garbage], @[AttributedTextType, wrongClass],
                               @[@"RDTextType", garbage]];
            for (NSArray *entry in cases) {
                [board declareTypes:@[entry[0], NSPasteboardTypeString] owner:nil];
                [board setString:@"plain fallback" forType:NSPasteboardTypeString];
                [board setData:entry[1] forType:entry[0]];
                view.string = @"left OLD right";
                view.selectedRange = NSMakeRange(5, 3);
                [view paste:nil];
                NSCAssert([view.string isEqualToString:@"left plain fallback right"],
                          @"Malformed %@ data falls back to plain text, got %@", entry[0], view.string);
            }
        } @finally {
            method_setImplementation(getter, original);
            imp_removeBlock(replacement);
            [board releaseGlobally];
        }
    }
}

int main(void) {
    [NSApplication sharedApplication];
    dispatch_async(dispatch_get_main_queue(), ^{
        checkPaste(YES);
        checkPaste(NO);
        checkMalformed();
        exit(0);
    });
    [NSApp run];
}
'''


class MUSHStyledPasteTests(unittest.TestCase):
    def test_paste_preserves_styles_selection_validation_and_undo(self):
        with tempfile.TemporaryDirectory(prefix="atlantis-mush-paste.") as directory:
            source = Path(directory) / "probe.m"
            executable = source.with_suffix("")
            source.write_text(PROBE)
            subprocess.run([
                "xcrun", "clang", "-Wno-deprecated-declarations", "-framework", "AppKit",
                "-I", str(ROOT / "Misc"), "-I", str(ROOT / "Core"), str(source),
                str(ROOT / "Misc" / "RDMUSHTextView.m"), str(ROOT / "Core" / "AtlantisProfile.m"),
                "-o", str(executable),
            ], check=True)
            subprocess.run([executable], check=True, timeout=30)


if __name__ == "__main__":
    unittest.main()
