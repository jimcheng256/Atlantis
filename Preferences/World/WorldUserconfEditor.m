//
//  WorldUserconfEditor.m
//  Atlantis
//
//  Created by Rachel Blackman on 3/19/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import "WorldUserconfEditor.h"
#import "Atlantis-Swift.h"


@implementation WorldUserconfEditor

+ (BOOL) globalTab
{
    return YES;
}

- (id) initWithWorld:(RDAtlantisWorldPreferences *)prefs forCharacter:(NSString *) character
{
    self = [super initWithWorld:prefs forCharacter:character];
    if (self) {
        _rdUserConf = [[NSDictionary dictionary] mutableCopy];
        _rdUserConfKeys = [[NSArray array] mutableCopy];
        _rdUserConfStored = NO;
        [self loadConfigurationNibNamed:@"WorldConf_UserConf"];
        [_rdUserConfTable setDelegate:self];
        [_rdUserConfTable setDataSource:self];
        [self worldWasUpdated:nil];
    }
    return self;
}

- (void) dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [self commitOnTeardown];
    [self finishEditing];
    [_rdUserConfTable setDelegate:nil];
    [_rdUserConfTable setDataSource:nil];
    [_rdUserConf release];
    [_rdUserConfKeys release];
    [super dealloc];
}

- (NSString *) configTabName
{
    return @"User Variables";
}

- (NSView *) configTabView
{
    return _rdConfigView;
}

- (void) finalCommit
{
    NSDictionary *userConf = [NSDictionary dictionaryWithDictionary:_rdUserConf];
    [[self preferences] setPreference:userConf forKey:@"atlantis.userconf" withCharacter:[self character]];
}

- (void) worldWasUpdated:(NSNotification *)notification
{
    if ([self shouldUpdateForNotification:notification]) {
        NSDictionary *newUserConf = [[self preferences] preferenceForKey:@"atlantis.userconf" withCharacter:[self character] fallback:NO];
        
        if (newUserConf) {
            [[_rdConfigView window] makeFirstResponder:[_rdConfigView window]];
            [_rdUserConf release];
            _rdUserConf = [[NSDictionary dictionaryWithDictionary:newUserConf] mutableCopy];
            [_rdUserConfKeys removeAllObjects];
            [_rdUserConfKeys addObjectsFromArray:[_rdUserConf keysSortedByValueUsingSelector:@selector(compare:)]];
            [_rdUserConfTable reloadData];
            _rdUserConfStored = YES;
        }
        else if (_rdUserConfStored) {
            // Another writer removed the variables this tab loaded. Adopt the
            // removal rather than saving the old dictionary back at commit.
            // A world that never had variables keeps the variables being added.
            [[_rdConfigView window] makeFirstResponder:[_rdConfigView window]];
            [_rdUserConf release];
            _rdUserConf = [[NSMutableDictionary alloc] init];
            [_rdUserConfKeys removeAllObjects];
            [_rdUserConfTable reloadData];
            _rdUserConfStored = NO;
        }
    }
}

#pragma mark Table Datasource

- (NSInteger)numberOfRowsInTableView:(NSTableView *)aTableView
{
    return (NSInteger)[_rdUserConfKeys count];
}

- (id)tableView:(NSTableView *)aTableView objectValueForTableColumn:(NSTableColumn *)aTableColumn row:(NSInteger)rowIndex
{
    NSString *curKey = [_rdUserConfKeys objectAtIndex:rowIndex];
    NSString *curValue = [_rdUserConf objectForKey:curKey];
    
    if ([[aTableColumn identifier] isEqualToString:@"userconfKey"]) {
        return curKey;
    }
    else if ([[aTableColumn identifier] isEqualToString:@"userconfValue"]) {
        return curValue;
    }
    
    return nil;
}

- (void)tableView:(NSTableView *)aTableView setObjectValue:(id)anObject forTableColumn:(NSTableColumn *)aTableColumn row:(NSInteger)rowIndex
{
    NSString *curKey = [_rdUserConfKeys objectAtIndex:rowIndex];
    NSString *curValue = [_rdUserConf objectForKey:curKey];

    if ([[aTableColumn identifier] isEqualToString:@"userconfKey"]) {
        if (![anObject isEqualToString:curKey]) {
            if (![_rdUserConf objectForKey:anObject]) {
                [_rdUserConf setObject:curValue forKey:anObject];
                [_rdUserConf removeObjectForKey:curKey];
                [_rdUserConfKeys replaceObjectAtIndex:rowIndex withObject:anObject];
                [_rdUserConfTable reloadData];
            }
        }
    }
    else if ([[aTableColumn identifier] isEqualToString:@"userconfValue"]) {
        if (anObject)
            [_rdUserConf setObject:anObject forKey:curKey];
        else
            [_rdUserConf setObject:@"" forKey:curKey];
        [_rdUserConfTable reloadData];
    }
}

#pragma mark Commands

- (void) addButton:(id) sender
{
    [[_rdConfigView window] makeFirstResponder:[_rdConfigView window]];

    int counter = 1;
    NSString *test;
    
    test = [_rdUserConf objectForKey:@"<name>"];
    while (test) {
        counter++;
        test = [_rdUserConf objectForKey:[NSString stringWithFormat:@"<name%d>", counter]];
    }
    
    if (counter == 1) {
        [_rdUserConf setObject:@"<value>" forKey:@"<name>"];
        [_rdUserConfKeys addObject:@"<name>"];
    }
    else {
        NSString *tempString = [NSString stringWithFormat:@"<name%d>", counter];
        [_rdUserConf setObject:@"<value>" forKey:tempString];
        [_rdUserConfKeys addObject:tempString];
    }

    [_rdUserConfTable reloadData];
    
    NSUInteger selectedRow = [_rdUserConfKeys count] - 1;
    [_rdUserConfTable selectRowIndexes:[NSIndexSet indexSetWithIndex:selectedRow] byExtendingSelection:NO];
    [_rdUserConfTable editColumn:0 row:(NSInteger)selectedRow withEvent:nil select:YES];
}

- (void) deleteButton:(id) sender
{
    NSWindow *window = [_rdConfigView window];
    if (!window || ![window makeFirstResponder:window]) {
        return;
    }

    NSInteger row = [_rdUserConfTable selectedRow];
    if (row < 0 || (NSUInteger)row >= [_rdUserConfKeys count]) {
        return;
    }

    NSMutableDictionary *userConf = _rdUserConf;
    NSString *key = [_rdUserConfKeys objectAtIndex:row];
    [RemovalConfirmation presentForWindow:window
                                 itemType:@"variable"
                                 itemName:key
                                onConfirm:^{
        if (_rdUserConf != userConf || ![userConf objectForKey:key]) {
            return;
        }
        [userConf removeObjectForKey:key];
        [_rdUserConfKeys removeObject:key];
        [_rdUserConfTable reloadData];
    }];
}
@end
