//
//  WorldHighlightEditor.m
//  Atlantis
//
//  Created by Rachel Blackman on 3/11/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import "WorldHighlightEditor.h"
#import "RDColorWellCell.h"
#import "HighlightEvent.h"
#import "Atlantis-Swift.h"

@implementation WorldHighlightEditor

+ (BOOL) globalTab
{
    return YES;
}

- (id) initWithWorld:(RDAtlantisWorldPreferences *)prefs forCharacter:(NSString *) character
{
    self = [super initWithWorld:prefs forCharacter:character];
    if (self) {
        [self loadConfigurationNibNamed:@"WorldConf_Highlights"];

        [[_rdHighlightTypeColumn dataCell] removeAllItems];
        [[_rdHighlightTypeColumn dataCell] addItemWithTitle:@"begins with"];
        [[_rdHighlightTypeColumn dataCell] addItemWithTitle:@"is"];
        [[_rdHighlightTypeColumn dataCell] addItemWithTitle:@"contains"];
        [[_rdHighlightTypeColumn dataCell] addItemWithTitle:@"matches regexp"];
        
        [_rdHighlightTypeButton removeAllItems];
        [_rdHighlightTypeButton addItemWithTitle:@"begins with"];
        [_rdHighlightTypeButton addItemWithTitle:@"is"];
        [_rdHighlightTypeButton addItemWithTitle:@"contains"];
        [_rdHighlightTypeButton addItemWithTitle:@"matches regexp"];

        NSArray *tempArray = [prefs preferenceForKey:@"atlantis.highlights" withCharacter:character fallback:NO];
        if (tempArray) {
            _rdHighlights = [tempArray mutableCopy];
        }
        else {
            _rdHighlights = [[NSMutableArray alloc] init];
        }
        
        _rdStoredHighlights = [tempArray copy];
        _rdSelfUpdate = NO;
        
        [_rdHighlightsTable setDelegate:self];
        [_rdHighlightsTable setDataSource:self];
        
        [_rdHighlightPattern setDelegate:self];
        
    }
    return self;
}

- (void) dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [self commitOnTeardown];
    [self finishEditing];
    [_rdHighlightsTable setDelegate:nil];
    [_rdHighlightsTable setDataSource:nil];
    [_rdHighlightPattern setDelegate:nil];
    [_rdForegroundColorWell deactivate];
    [_rdBackgroundColorWell deactivate];
    [_rdHighlights release];
    [_rdStoredHighlights release];
    [super dealloc];
}

- (NSString *) configTabName
{
    return @"Highlights";
}

- (NSView *) configTabView
{
    return _rdConfigView;
}

- (void) finalCommit
{
    _rdSelfUpdate = YES;
    [_rdStoredHighlights release];
    _rdStoredHighlights = [_rdHighlights count] ? [_rdHighlights copy] : nil;
    if (_rdHighlights && [_rdHighlights count])
        [[self preferences] setPreference:[NSArray arrayWithArray:_rdHighlights] forKey:@"atlantis.highlights" withCharacter:[self character]];
    else
        [[self preferences] removePreferenceForKey:@"atlantis.highlights" withCharacter:[self character]];
    _rdSelfUpdate = NO;
}

- (void) worldWasUpdated:(NSNotification *)notification
{
    if (!_rdSelfUpdate && [self shouldUpdateForNotification:notification]) {
        NSArray *stored = [[self preferences] preferenceForKey:@"atlantis.highlights" withCharacter:[self character] fallback:NO];
        if (stored != _rdStoredHighlights && ![stored isEqualToArray:_rdStoredHighlights]) {
            // The edit in progress belongs to a list that has been replaced.
            [_rdHighlightsTable abortEditing];
            [_rdHighlightPattern abortEditing];
            [_rdStoredHighlights release];
            _rdStoredHighlights = [stored copy];
            [_rdHighlights release];
            _rdHighlights = [stored mutableCopy];
            [_rdHighlightsTable reloadData];
            [self refreshSelection];
        }
        else {
            // Keep a new highlight that isn't saved yet (#71). Reloading ends
            // an edit in the table, which saves it.
            [_rdHighlightsTable reloadData];
        }
    }
}

#pragma mark Table Delegate

- (void)tableViewSelectionDidChange:(NSNotification *)aNotification
{
    [self refreshSelection];
}

- (HighlightEvent *)highlightAtRow:(NSInteger)row
{
    return row >= 0 && (NSUInteger)row < [_rdHighlights count] ? [_rdHighlights objectAtIndex:(NSUInteger)row] : nil;
}

- (void)refreshSelection
{
    HighlightEvent *event = [self highlightAtRow:[_rdHighlightsTable selectedRow]];
    
    if (event) {
        [_rdRemoveHighlightButton setEnabled:YES];
    
        [_rdHighlightUseBgButton setEnabled:YES];
        [_rdHighlightUseFgButton setEnabled:YES];
        [_rdHighlightTypeButton setEnabled:YES];
        [_rdHighlightPattern setEnabled:YES];

        NSColor *fg = [event foreground];
        NSColor *bg = [event background];
        
        if (fg) {
            [_rdHighlightUseFgButton setState:NSControlStateValueOn];
            [_rdForegroundColorWell setEnabled:YES];
            [_rdForegroundColorWell setColor:fg];
        }
        else {
            [_rdHighlightUseFgButton setState:NSControlStateValueOff];
            [_rdForegroundColorWell setEnabled:NO];
        }

        if (bg) {
            [_rdHighlightUseBgButton setState:NSControlStateValueOn];
            [_rdBackgroundColorWell setEnabled:YES];
            [_rdBackgroundColorWell setColor:bg];
        }
        else {
            [_rdHighlightUseBgButton setState:NSControlStateValueOff];
            [_rdBackgroundColorWell setEnabled:NO];
        }
        
        [_rdHighlightTypeButton selectItemAtIndex:[[event pattern] type]];
        [_rdHighlightPattern setStringValue:[[event pattern] pattern]];
    }
    else {
        [_rdRemoveHighlightButton setEnabled:NO];
        
        [_rdHighlightUseBgButton setEnabled:NO];
        [_rdHighlightUseFgButton setEnabled:NO];
        [_rdHighlightTypeButton setEnabled:NO];
        [_rdHighlightPattern setEnabled:NO];
        
        [_rdHighlightPattern setStringValue:@""];
        [_rdHighlightTypeButton selectItemAtIndex:0];
        
        [_rdForegroundColorWell setEnabled:NO];
        [_rdBackgroundColorWell setEnabled:NO];
    }
}

#pragma mark Table Data Source

- (NSInteger) numberOfRowsInTableView:(NSTableView *)tableView
{
    return (NSInteger)[_rdHighlights count];
}

- (id)tableView:(NSTableView *)aTableView objectValueForTableColumn:(NSTableColumn *)aTableColumn row:(NSInteger)rowIndex
{
    HighlightEvent *tempevent = [self highlightAtRow:rowIndex];
    
    if (tempevent) {
        if ([[aTableColumn identifier] isEqualToString:@"highlightFg"]) {
            return [tempevent foreground];
        }
        else if ([[aTableColumn identifier] isEqualToString:@"highlightBg"]) {
            return [tempevent background];
        }
        else if ([[aTableColumn identifier] isEqualToString:@"highlightType"]) {
            return [NSNumber numberWithInt:[[tempevent pattern] type]];
        }
        else if ([[aTableColumn identifier] isEqualToString:@"highlightPattern"]) {
            return [[tempevent pattern] pattern];
        }
    }
    
    return nil;
}

- (void)tableView:(NSTableView *)aTableView setObjectValue:(id)anObject forTableColumn:(NSTableColumn *)aTableColumn row:(NSInteger)rowIndex
{
    HighlightEvent *tempevent = [self highlightAtRow:rowIndex];
    
    RDStringPattern *newPattern = nil;
    
    if (tempevent) {
        if ([[aTableColumn identifier] isEqualToString:@"highlightType"]) {
            newPattern = [RDStringPattern patternWithString:[[tempevent pattern] pattern] type:[anObject intValue]];
        }
        else if ([[aTableColumn identifier] isEqualToString:@"highlightPattern"]) {
            newPattern = [RDStringPattern patternWithString:anObject type:[[tempevent pattern] type]];
        }
        
        if (newPattern) {
            [tempevent setPattern:newPattern];
            [self refreshSelection];
        }            
    }
}

#pragma mark Actions

- (void) controlTextDidEndEditing:(NSNotification *) notification
{
    HighlightEvent *event = [self highlightAtRow:[_rdHighlightsTable selectedRow]];
    
    if (event) {
        RDStringPattern *newPattern = 
            [RDStringPattern patternWithString:[_rdHighlightPattern stringValue] type:[[event pattern] type]];
        [event setPattern:newPattern];
        [_rdHighlightsTable reloadData];
        [self finalCommit];
    }
}


- (IBAction) addHighlight:(id) sender
{
    HighlightEvent *event = [[HighlightEvent alloc] init];
    
    if (!_rdHighlights) {
        _rdHighlights = [[NSMutableArray alloc] init];
    }
    
    [_rdHighlights addObject:event];
    [_rdHighlightsTable reloadData];
    NSUInteger row = [_rdHighlights indexOfObject:event];
    if (row != NSNotFound) {
        [_rdHighlightsTable selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
    }
}

- (IBAction) removeHighlight:(id) sender
{
    NSWindow *window = [_rdHighlightsTable window];
    NSInteger row = [_rdHighlightsTable selectedRow];
    NSMutableArray *highlights = _rdHighlights;
    if (!window || row < 0 || (NSUInteger)row >= [highlights count]) {
        return;
    }

    HighlightEvent *event = [highlights objectAtIndex:row];
    [RemovalConfirmation presentForWindow:window
                                 itemType:@"highlight"
                                 itemName:[[event pattern] pattern]
                                onConfirm:^{
        NSWindow *editorWindow = [_rdHighlightsTable window];
        [editorWindow makeFirstResponder:editorWindow];
        if (_rdHighlights != highlights) {
            return;
        }

        NSUInteger index = [highlights indexOfObjectIdenticalTo:event];
        if (index != NSNotFound) {
            [highlights removeObjectAtIndex:index];
            [_rdHighlightsTable reloadData];
            [self finalCommit];
        }
    }];
}

- (IBAction) toggleForeground:(id) sender
{
    HighlightEvent *event = [self highlightAtRow:[_rdHighlightsTable selectedRow]];
    
    if (event) {
        if ([_rdHighlightUseFgButton state] == NSControlStateValueOn) {
            NSColor *tempFg = [_rdForegroundColorWell color];
    
            [_rdForegroundColorWell setEnabled:YES];
            [event setForeground:tempFg];
        }
        else {
            [event setForeground:nil];
            [_rdForegroundColorWell setEnabled:NO];
        }
        
        [_rdHighlightsTable reloadData];
        [self finalCommit];
    }
}

- (IBAction) toggleBackground:(id) sender
{
    HighlightEvent *event = [self highlightAtRow:[_rdHighlightsTable selectedRow]];
    
    if (event) {
        if ([_rdHighlightUseBgButton state] == NSControlStateValueOn) {
            NSColor *tempBg = [_rdBackgroundColorWell color];
    
            [_rdBackgroundColorWell setEnabled:YES];
            [event setBackground:tempBg];
        }
        else {
            [event setBackground:nil];
            [_rdBackgroundColorWell setEnabled:NO];
        }

        [_rdHighlightsTable reloadData];
        [self finalCommit];
    }

}

- (IBAction) changePatternType:(id) sender
{
    HighlightEvent *event = [self highlightAtRow:[_rdHighlightsTable selectedRow]];
    
    if (event) {
        NSInteger position = [_rdHighlightTypeButton indexOfSelectedItem];
        if (position < RDPatternBeginsWith || position > RDPatternRegexp) {
            return;
        }

        RDStringPattern *newPattern =
            [RDStringPattern patternWithString:[[event pattern] pattern] type:(int)position];
        [event setPattern:newPattern];
        [_rdHighlightsTable reloadData];
        [self finalCommit];
    }
}

- (IBAction) changeColor:(id) sender
{
    HighlightEvent *event = [self highlightAtRow:[_rdHighlightsTable selectedRow]];
    
    if (event) {
        if (sender == _rdForegroundColorWell) {
            NSColor *fg = [_rdForegroundColorWell color];
            [event setForeground:fg];
        }
        else if (sender == _rdBackgroundColorWell) {
            NSColor *bg = [_rdBackgroundColorWell color];
            [event setBackground:bg];    
        }
        
        [_rdHighlightsTable reloadData];
        [self finalCommit];
    }
}

@end
