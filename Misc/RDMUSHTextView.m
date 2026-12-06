//
//  RDMUSHTextView.m
//  Atlantis
//
//  Created by Rachel Blackman on 7/18/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import "RDMUSHTextView.h"
#import "RDAtlantisApplication.h"
#import "AtlantisProfile.h"

@implementation RDMUSHTextView

- (id) initWithFrame:(NSRect) frame
{
    self = [super initWithFrame:frame];
    if (self) {
        _rdBaseCursor = nil;
    }
    return self;
}

- (void) awakeFromNib
{
    _rdBaseCursor = nil;
}

- (void) dealloc
{
    [_rdBaseCursor release];
    [super dealloc];
}

- (void) copy:(id) sender
{
    NSRange selected = [self selectedRange];
    if (selected.length) {
        NSAttributedString *string = [[self textStorage] attributedSubstringFromRange:selected];
        NSPasteboard *generalPboard = [NSPasteboard generalPasteboard];
        // Styled text is a keyed archive under a private type. Older builds
        // don't read this type, so they paste the plain-text copy.
        [generalPboard declareTypes:[NSArray arrayWithObjects:NSPasteboardTypeString,@"net.riverdark.atlantis.attributed-text",nil] owner:nil];
        [generalPboard setString:[string string] forType:NSPasteboardTypeString];
        [generalPboard setData:[NSKeyedArchiver archivedDataWithRootObject:string requiringSecureCoding:NO error:NULL] forType:@"net.riverdark.atlantis.attributed-text"];
    }
    else {
        NSBeep();
    }
}

- (void)recolorCursor
{
//    if ([RDAtlantisApplication isTiger]) {
        if (!_rdBaseCursor) {
            NSCursor *iBeam = [NSCursor IBeamCursor];
            NSImage *iBeamImg = [[iBeam image] copy];
            NSRect imgRect = {NSZeroPoint, [iBeamImg size]};
            [iBeamImg lockFocus];

            NSColor *tempBackground = [[self backgroundColor] colorUsingColorSpace:[NSColorSpace genericRGBColorSpace]];

            float backgroundRed = [tempBackground redComponent];
            float backgroundGreen = [tempBackground blueComponent];
            float backgroundBlue = [tempBackground greenComponent];
            
            NSColor *tempColor = [NSColor colorWithCalibratedRed:(1.0 - backgroundRed) green:(1.0 - backgroundGreen) blue:(1.0 - backgroundBlue) alpha:1.0];            
            [tempColor set];
                        
            NSRectFillUsingOperation(imgRect, NSCompositingOperationSourceAtop);
            [iBeamImg unlockFocus];
            _rdBaseCursor = [[NSCursor alloc] initWithImage:iBeamImg hotSpot:[iBeam hotSpot]];
            [iBeamImg release];
        }
        [[self enclosingScrollView] setDocumentCursor:_rdBaseCursor];
        [self addCursorRect:[self visibleRect] cursor:_rdBaseCursor];
//    }
}


- (void) setBackgroundColor:(NSColor *)color
{
    [super setBackgroundColor:color];
    [_rdBaseCursor release];
    _rdBaseCursor = nil;
    [self recolorCursor];
}

- (void)resetCursorRects
{
    [super resetCursorRects];
    [self recolorCursor];
}

- (void) mouseEntered:(NSEvent *)theEvent
{
    [self recolorCursor];
}

/*
- (void) mouseMoved:(NSEvent *)theEvent
{
    [self recolorCursor];
} */

- (void) mouseDown:(NSEvent *)theEvent
{
    [super mouseDown:theEvent];
    [self recolorCursor];
}

- (void) mouseUp:(NSEvent *)theEvent
{
    [super mouseUp:theEvent];
    [self resetCursorRects];
}

- (void) doCommandBySelector:(SEL)selector
{
    [super doCommandBySelector:selector];
}

- (void) insertNewline:(id) sender
{
    [super insertNewline:sender];
}

- (NSAttributedString *) styledPasteboardString
{
    NSPasteboard *pasteboard = [NSPasteboard generalPasteboard];
    NSData *data = [pasteboard dataForType:@"net.riverdark.atlantis.attributed-text"];
    if (data) {
        NSAttributedString *string = RDAtlantisDecodeArchive(data, [NSAttributedString class], @"styled pasteboard text");
        if (string)
            return string;
    }

    data = [pasteboard dataForType:@"RDTextType"];
    if (data) {
        id string = nil;
        @try {
            // Lemuria's RDTextView copy and Atlantis builds before commit 6a0b39f
            // still write NSArchiver data under RDTextType, and only the
            // deprecated NSUnarchiver reads it. Remove this reader once Lemuria
            // writes the keyed type.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
            string = [NSUnarchiver unarchiveObjectWithData:data];
#pragma clang diagnostic pop
        } @catch (NSException *exception) {
            NSLog(@"Could not decode legacy styled pasteboard text: %@", exception.reason);
        }
        if ([string isKindOfClass:[NSAttributedString class]])
            return string;
    }
    return nil;
}

- (void) paste:(id) sender
{
    NSAttributedString *string = [self styledPasteboardString];
    if (string) {
        NSRange range = [self hasMarkedText] ? [self markedRange] : [self selectedRange];
        if ([self performValidatedReplacementInRange:range withAttributedString:string]) {
            [self setSelectedRange:NSMakeRange(range.location + [string length], 0)];
            [self scrollRangeToVisible:[self selectedRange]];
        }
    }
    else
        [super paste:sender];
}

- (void) drawRect:(NSRect)dirtyRect
{
    [super drawRect:[self bounds]];
}

@end
