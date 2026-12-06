//
//  RDBlockingOutlineView.m
//  Atlantis
//
//  Created by Rachel Blackman on 3/13/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import "RDBlockingOutlineView.h"

@protocol RDBlockingOutlineViewDelegate <NSOutlineViewDelegate>
- (BOOL) outlineView:(NSOutlineView *)outlineView clickedItem:(id) item inColumn:(NSTableColumn *)tableColumn;
@end

@implementation RDBlockingOutlineView

// make return and tab only end editing, and not cause other cells to edit

- (void) textDidEndEditing: (NSNotification *) notification
{
    NSDictionary *userInfo = [notification userInfo];

    int textMovement = [[userInfo valueForKey:@"NSTextMovement"] intValue];

    if (textMovement == NSReturnTextMovement
        || textMovement == NSTabTextMovement
        || textMovement == NSBacktabTextMovement) {

        NSMutableDictionary *newInfo;
        newInfo = [NSMutableDictionary dictionaryWithDictionary: userInfo];

        [newInfo setObject: [NSNumber numberWithInt: NSIllegalTextMovement]
                 forKey: @"NSTextMovement"];

        notification =
            [NSNotification notificationWithName: [notification name]
                                       object: [notification object]
                                       userInfo: newInfo];

    }

    [super textDidEndEditing: notification];
    [[self window] makeFirstResponder:self];

} // textDidEndEditing

- (void) mouseDown:(NSEvent *)theEvent
{
	NSEvent *nextEvent = [NSApp
		nextEventMatchingMask:NSEventMaskLeftMouseDragged|NSEventMaskLeftMouseUp
					untilDate:[NSDate distantFuture] // or perhaps some reasonable time-out
					   inMode:NSEventTrackingRunLoopMode
					  dequeue:NO];	// don't dequeue in case it's not a drag
	
	if ([nextEvent type] != NSEventTypeLeftMouseDragged) {
        BOOL blockMe = NO;
        
        if ([nextEvent type] == NSEventTypeLeftMouseUp) {
            NSPoint clickPoint = [self convertPoint:[theEvent locationInWindow] fromView:nil];
            
            NSInteger row = [self rowAtPoint:clickPoint];
            NSInteger col = [self columnAtPoint:clickPoint];
            if (row >= 0 && col >= 0) {
                id<RDBlockingOutlineViewDelegate> delegate = (id<RDBlockingOutlineViewDelegate>)[self delegate];
                if ([delegate respondsToSelector:@selector(outlineView:clickedItem:inColumn:)])
                    blockMe = [delegate outlineView:self clickedItem:[self itemAtRow:row] inColumn:[[self tableColumns] objectAtIndex:col]];
            }
        }
        
        if (!blockMe)
            [super mouseDown:theEvent];
    }
    else
        [super mouseDown:theEvent];

}

@end
