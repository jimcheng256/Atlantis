//
//  EventEditor.m
//  LemuriaTestbed
//
//  Created by Rachel Blackman on 2/24/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import "EventEditor.h"
#import "EventCollection.h"
#import "EventDataProtocol.h"
#import "EventConditionProtocol.h"
#import "EventActionProtocol.h"

#import "BaseAction.h"
#import "BaseCondition.h"

#import "ActionPicker.h"
#import "ConditionPicker.h"

#import "RDAtlantisEventItem.h"
#import "Atlantis-Swift.h"

#include <limits.h>
#import <objc/runtime.h>
#import <objc/message.h>


@interface EventEditorChainTarget : NSObject {
    __weak EventEditor *_editor;
}
- (instancetype)initWithEditor:(EventEditor *)editor;
@end

@interface EventEditor () {
    __weak id<EventEditorDelegate> _rdDelegate;
    NSArray *_rdNibObjects;
    EventEditorChainTarget *_rdChainTarget;
}
- (void) eventDoubleClicked:(id) sender;
- (void) chainedListViewSelectionDidChange:(RDChainedListView *)chainView;
- (void) moveUp:(id)sender;
- (void) moveDown:(id)sender;
@end

@implementation EventEditorChainTarget

- (instancetype)initWithEditor:(EventEditor *)editor
{
    self = [super init];
    if (self)
        _editor = editor;
    return self;
}

- (void)chainedListViewSelectionDidChange:(RDChainedListView *)chainView
{
    [_editor chainedListViewSelectionDidChange:chainView];
}

- (void)moveUp:(id)sender
{
    [_editor moveUp:sender];
}

- (void)moveDown:(id)sender
{
    [_editor moveDown:sender];
}

@end

static NSImage *s_upArrow;
static NSImage *s_downArrow;

@implementation EventEditor

#pragma mark Initialization and Setup

- (id) init
{
    self = [super init];
    if (self) {
        NSArray *topLevelObjects = nil;
        if ([[NSBundle mainBundle] loadNibNamed:@"EventEditor" owner:self topLevelObjects:&topLevelObjects]) {
            _rdNibObjects = [topLevelObjects retain];
        } else {
            NSLog(@"Editor view could not load its own NIB!");
        }
        
        if (!s_upArrow) {
            s_upArrow = [[NSImage alloc] initByReferencingFile:[[NSBundle mainBundle] pathForImageResource:@"uparrow"]];
        }
        if (!s_downArrow) {
            s_downArrow = [[NSImage alloc] initByReferencingFile:[[NSBundle mainBundle] pathForImageResource:@"downarrow"]];
        }
        
        _rdNoRedraw = NO;
    }
    return self;
}

- (void) awakeFromNib
{
    // Lemuria retains its chain-view delegate, and option buttons borrow that target.
    _rdChainTarget = [[EventEditorChainTarget alloc] initWithEditor:self];

    // Setup Condition chain view
    [_rdConditionChainView setBackground:[NSColor whiteColor]];
    [_rdConditionChainView setFrame:[[_rdConditionScrollView contentView] bounds]];
    [_rdConditionChainView setDelegate:_rdChainTarget];
    [_rdConditionChainView setAutocollapse:YES];

    // Setup Action chain view
    [_rdActionChainView setBackground:[NSColor whiteColor]];
    [_rdActionChainView setFrame:[[_rdActionScrollView contentView] bounds]];
    [_rdActionChainView setDelegate:_rdChainTarget];
    [_rdActionChainView setAutocollapse:YES];
    
    // We have no event data
    _rdEventData = nil;

    // We are the data source for the navigation table
    [_rdTableView setDataSource:self];
    [_rdTableView setDoubleAction:@selector(eventDoubleClicked:)];
    [_rdTableView setTarget:self];
    [_rdTableView setDelegate:self];
    
    [_rdRemoveActionButton setEnabled:NO];
    [_rdRemoveConditionButton setEnabled:NO];
    
    NSInteger tempIndex = [_rdTabView indexOfTabViewItemWithIdentifier:@"eventConds"];
    _rdCondItem = [[_rdTabView tabViewItemAtIndex:tempIndex] retain];    
}

- (void) dealloc
{
    [_rdActionChainView removeAllItems];
    [_rdCondItem release];
    [_rdEventData release];
    [_rdNibObjects release];
    [_rdChainTarget release];
    [super dealloc];
}

#pragma mark Data Accessors

- (NSView *) editorView
{
    return _rdEditorContentView;
}

- (void) setDataRepresentation:(EventCollection *) eventData
{
    BOOL replacingCollection = _rdEventData && _rdEventData != eventData;
    [eventData retain];
    [_rdEventData release];
    _rdEventData = eventData;

    id <EventDataProtocol> tempEvent = [_rdEventData eventAtIndex:0];
    
    if (tempEvent) {
        [self setForEventType:tempEvent];
    }

    // Reload data
    [_rdTableView reloadData];
    if (replacingCollection)
        [self resynchChainedView];
}

- (void) updateDataRepresentation
{
    [_rdTableView reloadData];
}

- (void) setForEventType:(id <EventDataProtocol>) tempEvent
{
    if (tempEvent) {
        NSTableColumn *descColumn = [_rdTableView tableColumnWithIdentifier:@"eventDesc"];
        NSTableColumn *nameColumn = [_rdTableView tableColumnWithIdentifier:@"eventName"];
        
        if (descColumn)
            [descColumn setEditable:[tempEvent eventCanEditDescription]];
        if (nameColumn)
            [nameColumn setEditable:[tempEvent eventCanEditName]];

        NSInteger condIndex = [_rdTabView indexOfTabViewItemWithIdentifier:@"eventConds"];
        
        if ((condIndex != NSNotFound) && ![tempEvent eventSupportsConditions]) {
            [_rdTabView removeTabViewItem:_rdCondItem];
            [_rdTabView setTabViewType:NSNoTabsNoBorder];
        }
        else if ((condIndex == NSNotFound) && [tempEvent eventSupportsConditions]) {
            [_rdTabView insertTabViewItem:_rdCondItem atIndex:0];
            [_rdTabView setTabViewType:NSTopTabsBezelBorder];
        }
    }
}

- (void) selectEvent:(id <EventDataProtocol>)event
{
    NSUInteger position = [_rdEventData indexOfEvent:event];
    
    if (position != NSNotFound && position < (NSUInteger)[_rdEventData eventsCount]) {
        [_rdTableView selectRowIndexes:[NSIndexSet indexSetWithIndex:position] byExtendingSelection:NO];
    }
}

#pragma mark ChainedListView 

- (void) chainedListViewSelectionDidChange:(RDChainedListView *) chainView
{
    RDChainedListItem *item = [chainView currentActiveItem];
    
    if (chainView == _rdConditionChainView) {
        if (!item) {
            [_rdRemoveConditionButton setEnabled:NO];
        }
        else {
            [_rdRemoveConditionButton setEnabled:YES];        
        }
    }
    else if (chainView == _rdActionChainView) {
        if (!item) {
            [_rdRemoveActionButton setEnabled:NO];
        }
        else {
            [_rdRemoveActionButton setEnabled:YES];        
        }
    }
}

#pragma mark Tableview Data Delegate

- (NSInteger) numberOfRowsInTableView:(NSTableView *) aTable
{
    if (aTable == _rdTableView) {
        // Sanity check
        if (_rdEventData) {
            return [_rdEventData eventsCount];
        }
    }
    
    return 0;
}

- (id)tableView:(NSTableView *)aTableView objectValueForTableColumn:(NSTableColumn *)aTableColumn row:(NSInteger)rowIndex
{
    if (_rdEventData && (aTableView == _rdTableView)) {
        if (rowIndex >= 0 && rowIndex < [_rdEventData eventsCount]) {
            id<EventDataProtocol> event = [_rdEventData eventAtIndex:(NSUInteger)rowIndex];
            
            if (event) {                
                if ([[aTableColumn identifier] isEqualToString:@"eventName"]) {
                    return [event eventName];
                }
                else if ([[aTableColumn identifier] isEqualToString:@"eventDesc"]) {
                    return [event eventDescription];
                }
                else if ([[aTableColumn identifier] isEqualToString:@"eventActive"]) {
                    return [NSNumber numberWithBool:[event eventIsEnabled]];
                }
                else {
                    return [event eventExtraData:[aTableColumn identifier]];
                }
            }
        }
    }
    
    return @"";
}

- (void)tableView:(NSTableView *)aTableView setObjectValue:(id)anObject forTableColumn:(NSTableColumn *)aTableColumn row:(NSInteger)rowIndex
{
    if (aTableView == _rdTableView && rowIndex >= 0 && rowIndex < [_rdEventData eventsCount]) {
        id <EventDataProtocol> event = [_rdEventData eventAtIndex:(NSUInteger)rowIndex];
        
        if (event) {
            if ([[aTableColumn identifier] isEqualToString:@"eventName"]) {
                if ([event eventCanEditName]) {
                    [event eventSetName:(NSString *)anObject];
                }
            }
            else if ([[aTableColumn identifier] isEqualToString:@"eventDesc"]) {
                if ([event eventCanEditDescription]) {
                    [event eventSetDescription:(NSString *)anObject];
                }
            }
            else if ([[aTableColumn identifier] isEqualToString:@"eventActive"]) {
                [event eventSetEnabled:[(NSNumber *)anObject boolValue]];
            }
            else {
                [event eventSetExtraData:anObject forName:[aTableColumn identifier]];
            }
        }
    }
}

- (void) moveUp:(id) sender
{
    NSInteger selected = [_rdTableView selectedRow];
    if (selected >= 0 && selected < [_rdEventData eventsCount]) {
        id <EventDataProtocol> event = [_rdEventData eventAtIndex:(NSUInteger)selected];
        NSArray *conditions = [event eventConditions];
        NSArray *actions = [event eventActions];

        if ([sender isKindOfClass:[RDAtlantisConditionItem class]]) {
            id <EventConditionProtocol> condition = [(RDAtlantisConditionItem *)sender itemCondition];

            NSUInteger index = [conditions indexOfObject:condition];
            if (index > 0 && index <= INT_MAX) {
                int destination = (int)(index - 1);
                [event eventMoveCondition:condition toPosition:destination];
                [_rdConditionChainView moveItem:sender toPosition:destination];
            }
        }
        else if ([sender isKindOfClass:[RDAtlantisActionItem class]]) {
            id <EventActionProtocol> action = [(RDAtlantisActionItem *)sender itemAction];

            NSUInteger index = [actions indexOfObject:action];
            if (index > 0 && index <= INT_MAX) {
                int destination = (int)(index - 1);
                [event eventMoveAction:action toPosition:destination];
                [_rdActionChainView moveItem:sender toPosition:destination];
            }
        }
    }
}

- (void) moveDown:(id) sender
{
    NSInteger selected = [_rdTableView selectedRow];
    if (selected >= 0 && selected < [_rdEventData eventsCount]) {
        id <EventDataProtocol> event = [_rdEventData eventAtIndex:(NSUInteger)selected];
        NSArray *conditions = [event eventConditions];
        NSArray *actions = [event eventActions];

        if ([sender isKindOfClass:[RDAtlantisConditionItem class]]) {
            id <EventConditionProtocol> condition = [(RDAtlantisConditionItem *)sender itemCondition];

            NSUInteger index = [conditions indexOfObject:condition];
            if (index < INT_MAX && index + 1 < [conditions count]) {
                int destination = (int)(index + 1);
                [event eventMoveCondition:condition toPosition:destination];
                [_rdConditionChainView moveItem:sender toPosition:destination];
            }
        }
        else if ([sender isKindOfClass:[RDAtlantisActionItem class]]) {
            id <EventActionProtocol> action = [(RDAtlantisActionItem *)sender itemAction];

            NSUInteger index = [actions indexOfObject:action];
            if (index < INT_MAX && index + 1 < [actions count]) {
                int destination = (int)(index + 1);
                [event eventMoveAction:action toPosition:destination];
                [_rdActionChainView moveItem:sender toPosition:destination];
            }
        }
    }

}

- (void)resynchChainedView
{
    NSInteger selected = [_rdTableView selectedRow];
    
    [_rdConditionChainView removeAllItems];
    [_rdActionChainView removeAllItems];
    
    if (selected >= 0 && selected < [_rdEventData eventsCount]) {
        id <EventDataProtocol> event = [_rdEventData eventAtIndex:(NSUInteger)selected];

        NSInteger condIndex = [_rdTabView indexOfTabViewItemWithIdentifier:@"eventConds"];
        
        if ((condIndex != NSNotFound) && ![event eventSupportsConditions]) {
            [_rdTabView removeTabViewItem:_rdCondItem];
            [_rdTabView setTabViewType:NSNoTabsNoBorder];
        }
        else if ((condIndex == NSNotFound) && [event eventSupportsConditions]) {
            [_rdTabView insertTabViewItem:_rdCondItem atIndex:0];
            [_rdTabView setTabViewType:NSTopTabsBezelBorder];
        }
        
        if ([event eventConditionsAnded]) {
            [_rdConditionType selectItemAtIndex:1];
        }
        else {
            [_rdConditionType selectItemAtIndex:0];
        }
        
        [_rdRemoveActionButton setEnabled:NO];
        [_rdRemoveConditionButton setEnabled:NO];
    
        NSArray *conditions = [event eventConditions];
        NSArray *actions = [event eventActions];
        
        if (conditions) {
            NSEnumerator *conditionEnum = [conditions objectEnumerator];
            
            id <EventConditionProtocol> conditionWalk;
            
            while (conditionWalk = [conditionEnum nextObject]) {
                NSView *configurationView = [conditionWalk conditionConfigurationView];
                NSString *conditionName = [conditionWalk conditionName];
                
                RDAtlantisConditionItem *newItem = [[RDAtlantisConditionItem alloc] initWithFrame:NSMakeRect(0,0,300,200)];
                [newItem setTitle:conditionName];
                [newItem setMainContentView:configurationView];
                [newItem setAlternateContentView:configurationView];
                [newItem setShowsAlternate:NO];
                [newItem setActive:NO];
                [newItem setItemCondition:conditionWalk];
                [newItem resynch];
                
                RDChainedListButton *upButton = [[RDChainedListButton alloc] initWithImage:s_upArrow action:@selector(moveUp:) target:_rdChainTarget];
                RDChainedListButton *downButton = [[RDChainedListButton alloc] initWithImage:s_downArrow action:@selector(moveDown:) target:_rdChainTarget];
                
                [newItem addOptionButton:downButton];
                [newItem addOptionButton:upButton];

                [_rdConditionChainView addItem:newItem];
                
                [upButton release];
                [downButton release];
                
                [newItem autorelease];
            }
        }

        if (actions) {
            NSEnumerator *actionEnum = [actions objectEnumerator];
            
            id <EventActionProtocol> actionWalk;
            
            while (actionWalk = [actionEnum nextObject]) {
                NSView *configurationView = [actionWalk actionConfigurationView];
                NSString *actionName = [actionWalk actionName];
                
                RDAtlantisActionItem *newItem = [[RDAtlantisActionItem alloc] initWithFrame:NSMakeRect(0,0,300,200)];
                [newItem setTitle:actionName];
                [newItem setMainContentView:configurationView];
                [newItem setAlternateContentView:configurationView];
                [newItem setShowsAlternate:NO];
                [newItem setActive:NO];
                [newItem setItemAction:actionWalk];
                [newItem resynch];

                RDChainedListButton *upButton = [[RDChainedListButton alloc] initWithImage:s_upArrow action:@selector(moveUp:) target:_rdChainTarget];
                RDChainedListButton *downButton = [[RDChainedListButton alloc] initWithImage:s_downArrow action:@selector(moveDown:) target:_rdChainTarget];
                
                [newItem addOptionButton:downButton];
                [newItem addOptionButton:upButton];
                
                [upButton release];
                [downButton release];                
                
                [_rdActionChainView addItem:newItem];                
                [newItem autorelease];
            }
        }
    }
    
    [_rdConditionChainView setNeedsDisplay:YES];
    [_rdActionChainView setNeedsDisplay:YES];
}

- (void)tableViewSelectionDidChange:(NSNotification *)aNotification
{
    [self refreshSelection];
}

- (void)refreshSelection
{
    if (_rdNoRedraw) {
        _rdNoRedraw = NO;
        return;
    }

    [self resynchChainedView];
}

- (void) eventDoubleClicked:(id) sender
{
    NSPoint mousePoint = [[_rdTableView window] mouseLocationOutsideOfEventStream];
    
    mousePoint = [_rdTableView convertPoint:mousePoint fromView:nil];
    
    NSInteger row = [_rdTableView rowAtPoint:mousePoint];
    NSInteger col = [_rdTableView columnAtPoint:mousePoint];
    NSArray<NSTableColumn *> *columns = [_rdTableView tableColumns];
    if (row < 0 || row >= [_rdEventData eventsCount] || col < 0 || (NSUInteger)col >= columns.count) {
        return;
    }

    NSTableColumn *colObj = [columns objectAtIndex:(NSUInteger)col];
    id <EventDataProtocol> event = [_rdEventData eventAtIndex:(NSUInteger)row];
    
    if (colObj && event) {
        if ([[colObj identifier] isEqualToString:@"eventName"]) {
            if ([event eventCanEditNameSpecial]) {
                [event eventEditNameHook];
                return;
            }
        }
        else if (![[colObj identifier] isEqualToString:@"eventDesc"] && ![[colObj identifier] isEqualToString:@"eventEnabled"]) {
            [event eventEditExtraDataHook:[colObj identifier]];
            return;
        }
    }
    
    // Handle Leopard event blocking, bleh.
    if ([[RDNestedViewManager manager] isLeopard])
        [_rdTableView editColumn:col row:row withEvent:nil select:YES];
}

#pragma mark Commands

- (void) enableEvent:(id) sender
{
    NSPoint mousePoint = [[_rdTableView window] mouseLocationOutsideOfEventStream];
    
    mousePoint = [_rdTableView convertPoint:mousePoint fromView:nil];
    
    NSInteger row = [_rdTableView rowAtPoint:mousePoint];
    NSInteger col = [_rdTableView columnAtPoint:mousePoint];
    NSArray<NSTableColumn *> *columns = [_rdTableView tableColumns];
    if (row < 0 || row >= [_rdEventData eventsCount] || col < 0 || (NSUInteger)col >= columns.count) {
        return;
    }

    NSTableColumn *colObj = [columns objectAtIndex:(NSUInteger)col];
    id <EventDataProtocol> event = [_rdEventData eventAtIndex:(NSUInteger)row];
    
    if (colObj && event) {
        if ([[colObj identifier] isEqualToString:@"eventActive"]) {
            [event eventSetEnabled:![event eventIsEnabled]];
            
            [_rdTableView reloadData];
        }
    }
}

- (void) moveEventUp:(id) sender
{
    id <EventDataProtocol> event = nil;
    NSInteger selected = [_rdTableView selectedRow];
    [[_rdTableView window] makeFirstResponder:[_rdTableView window]];
    
    NSInteger count = [_rdEventData eventsCount];
    if (selected >= 0 && selected < count) {
        event = [_rdEventData eventAtIndex:(NSUInteger)selected];
    
        if (event) {
            NSInteger newIndex = selected - 1;
            
            if (newIndex >= 0 && newIndex < count) {
                [_rdEventData moveEvent:event toIndex:(NSUInteger)newIndex];
                [_rdTableView reloadData];
                _rdNoRedraw = YES;
                [_rdTableView selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)newIndex]
                          byExtendingSelection:NO];
                _rdNoRedraw = NO;
            }
        }
    }
}

- (void) moveEventDown:(id) sender
{
    id <EventDataProtocol> event = nil;
    NSInteger selected = [_rdTableView selectedRow];
    [[_rdTableView window] makeFirstResponder:[_rdTableView window]];
    
    NSInteger count = [_rdEventData eventsCount];
    if (selected >= 0 && selected < count) {
        event = [_rdEventData eventAtIndex:(NSUInteger)selected];
    
        if (event) {
            NSInteger newIndex = selected + 1;
            
            if (newIndex >= 0 && newIndex < count) {
                [_rdEventData moveEvent:event toIndex:(NSUInteger)newIndex];
                [_rdTableView reloadData];
                _rdNoRedraw = YES;
                [_rdTableView selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)newIndex]
                          byExtendingSelection:NO];
                _rdNoRedraw = NO;
            }
        }
    }
}

- (void) addEvent:(id) sender
{
    if (_rdDelegate) {
        [_rdDelegate addEvent];
    }
}

- (void) removeEvent:(id) sender
{
    NSInteger selected = [_rdTableView selectedRow];
    EventCollection *collection = _rdEventData;
    id <EventDataProtocol> event = selected >= 0 && selected < [collection eventsCount]
        ? [collection eventAtIndex:(NSUInteger)selected] : nil;
    NSWindow *window = [_rdTableView window];

    if (self.confirmsEventRemoval && (!event || !window)) {
        return;
    }

    void (^removeSelectedEvent)(void) = ^{
        if (_rdEventData != collection) {
            return;
        }
        [[_rdTableView window] makeFirstResponder:[_rdTableView window]];
        if (event) {
            [collection removeEvent:event];
        }
        [_rdTableView reloadData];
        // #124: the table reports no change when another event moves into the
        // selected row.
        [self refreshSelection];
    };

    if (self.confirmsEventRemoval) {
        [RemovalConfirmation presentForWindow:window
                                       itemType:@"event"
                                       itemName:[event eventName]
                                      onConfirm:removeSelectedEvent];
    } else {
        removeSelectedEvent();
    }
}

- (void) changeConditionsAnded:(id) sender
{
    id <EventDataProtocol> event = nil;
    NSInteger selected = [_rdTableView selectedRow];
    
    if (selected >= 0 && selected < [_rdEventData eventsCount]) {
        event = [_rdEventData eventAtIndex:(NSUInteger)selected];
        
        if (event) {
            NSInteger mode = [_rdConditionType indexOfSelectedItem];
            if (mode == 0 || mode == 1) {
                [event eventSetConditionsAnded:mode == 1];
            }
        }
    }
}

- (void) addCondition:(id) sender
{
    id<EventEditorDelegate> delegate = _rdDelegate;
    if (![delegate respondsToSelector:@selector(newConditionPicked:context:)])
        return;

    id <EventDataProtocol> event = nil;
    NSInteger selected = [_rdTableView selectedRow];
    
    if (selected >= 0 && selected < [_rdEventData eventsCount]) {
        event = [_rdEventData eventAtIndex:(NSUInteger)selected];

        BaseCondition *condition = nil;
        
        if ([sender isKindOfClass:[NSMenuItem class]]) {
            Class aClass = [(NSMenuItem*)sender representedObject];            
            condition = [[[aClass alloc] init] autorelease];
        }        
        
        if (event && condition) {
            [delegate newConditionPicked:condition context:event];
        }
    }
}

- (void) removeCondition: (id) sender
{
    NSInteger selected = [_rdTableView selectedRow];
    EventCollection *collection = _rdEventData;
    id <EventDataProtocol> event = selected >= 0 && selected < [collection eventsCount]
        ? [collection eventAtIndex:(NSUInteger)selected] : nil;
    if (!event) {
        return;
    }

    RDChainedListView *chainView = _rdConditionChainView;
    RDChainedListItem *item = [chainView currentActiveItem];
    if (!item) {
        return;
    }

    unsigned itemPos = [chainView positionOfItem:item];
    NSArray *conditions = [event eventConditions];
    if (itemPos == UINT_MAX || itemPos >= [conditions count]) {
        return;
    }

    id <EventConditionProtocol> condition = [conditions objectAtIndex:itemPos];
    NSWindow *window = [_rdTableView window];
    if (!condition || (self.confirmsConditionRemoval && !window)) {
        return;
    }

    void (^removeSelectedCondition)(void) = ^{
        if (_rdEventData != collection || _rdConditionChainView != chainView) {
            return;
        }
        if ([[event eventConditions] indexOfObjectIdenticalTo:condition] == NSNotFound
            || [chainView positionOfItem:item] == UINT_MAX) {
            return;
        }
        [[_rdTableView window] makeFirstResponder:[_rdTableView window]];
        [event eventRemoveCondition:condition];
        [chainView removeItem:item];
        [chainView setNeedsDisplay:YES];
    };

    if (self.confirmsConditionRemoval) {
        [RemovalConfirmation presentForWindow:window
                                       itemType:@"condition"
                                       itemName:nil
                                      onConfirm:removeSelectedCondition];
    } else {
        removeSelectedCondition();
    }
}

- (void) addAction:(id) sender
{
    id <EventDataProtocol> event = nil;
    NSInteger selected = [_rdTableView selectedRow];
    
    if (selected >= 0 && selected < [_rdEventData eventsCount]) {
        event = [_rdEventData eventAtIndex:(NSUInteger)selected];
        
        BaseAction *action = nil;
        
        if ([sender isKindOfClass:[NSMenuItem class]]) {
            Class aClass = [(NSMenuItem*)sender representedObject];            
            action = [[[aClass alloc] init] autorelease];
        }        
        
        if (event && action && _rdDelegate) {
            [_rdDelegate newActionPicked:action context:event];
        }
    }
}

- (void) removeAction:(id) sender
{
    NSInteger selected = [_rdTableView selectedRow];
    EventCollection *collection = _rdEventData;
    id <EventDataProtocol> event = selected >= 0 && selected < [collection eventsCount]
        ? [collection eventAtIndex:(NSUInteger)selected] : nil;
    if (!event) {
        return;
    }

    RDChainedListView *chainView = _rdActionChainView;
    RDChainedListItem *item = [chainView currentActiveItem];
    if (!item) {
        return;
    }

    unsigned itemPos = [chainView positionOfItem:item];
    NSArray *actions = [event eventActions];
    if (itemPos == UINT_MAX || itemPos >= [actions count]) {
        return;
    }

    id <EventActionProtocol> action = [actions objectAtIndex:itemPos];
    NSWindow *window = [_rdTableView window];
    if (!action || (self.confirmsActionRemoval && !window)) {
        return;
    }

    void (^removeSelectedAction)(void) = ^{
        if (_rdEventData != collection || _rdActionChainView != chainView) {
            return;
        }
        if ([[event eventActions] indexOfObjectIdenticalTo:action] == NSNotFound
            || [chainView positionOfItem:item] == UINT_MAX) {
            return;
        }
        [[_rdTableView window] makeFirstResponder:[_rdTableView window]];
        [event eventRemoveAction:action];
        [chainView removeItem:item];
        [chainView setNeedsDisplay:YES];
    };

    if (self.confirmsActionRemoval) {
        [RemovalConfirmation presentForWindow:window
                                       itemType:@"action"
                                       itemName:nil
                                      onConfirm:removeSelectedAction];
    } else {
        removeSelectedAction();
    }
}

#pragma mark Delegate

- (void) setDelegate:(id<EventEditorDelegate>)delegate
{
    _rdDelegate = delegate;
    
    NSMenu *actions = delegate ? [[ActionPicker sharedPanel] menuForActions:[delegate actions] withTarget:self] : nil;
    NSMenu *conditions = delegate ? [[ConditionPicker sharedPanel] menuForConditions:[delegate conditions] withTarget:self] : nil;
    [_rdAddActionButton setMenu:actions forSegment:0];
    [_rdAddConditionButton setMenu:conditions forSegment:0];
    [actions release];
    [conditions release];
}

- (id<EventEditorDelegate>)delegate
{
    return _rdDelegate;
}

#pragma mark Customization

- (void) setNameColumnTitle:(NSString *) title
{
    NSTableColumn *nameColumn = [_rdTableView tableColumnWithIdentifier:@"eventName"];
    
    if (nameColumn) {
        [[nameColumn headerCell] setStringValue:title];
    }
}

- (void) setDescriptionColumnTitle:(NSString *) title
{
    NSTableColumn *descColumn = [_rdTableView tableColumnWithIdentifier:@"eventDesc"];
    
    if (descColumn) {
        [[descColumn headerCell] setStringValue:title];
    }
}


- (void) addExtraDataColumn:(NSString *) identifier withTitle:(NSString *) title andCell:(NSCell *) cell;
{
    if ([_rdTableView tableColumnWithIdentifier:identifier])
        return;
        
    NSTableColumn *newCol = [[NSTableColumn alloc] initWithIdentifier:identifier];
    [[newCol headerCell] setStringValue:title];
    [newCol setMinWidth:40.0f];
    if (cell)
        [newCol setDataCell:cell];
        
    [_rdTableView addTableColumn:newCol];
    [_rdTableView sizeToFit];
}

- (void) addExtraDataColumn:(NSString *) identifier withTitle:(NSString *) title andCell:(NSCell *) cell atIndex:(int) position;
{
    [self addExtraDataColumn:identifier withTitle:title andCell:cell];
    
    NSInteger colIndex = [_rdTableView columnWithIdentifier:identifier];
    NSInteger count = [_rdTableView numberOfColumns];
    if (colIndex >= 0 && colIndex < count && position >= 0 && position < count) {
        [_rdTableView moveColumn:colIndex toColumn:position];
    }
}

- (void) setExtraDataColumn:(NSString *)identifier isEditable:(BOOL)editable
{
    NSTableColumn *column = [_rdTableView tableColumnWithIdentifier:identifier];
    if (column) {
        [column setEditable:editable];
    }
} 

@end
