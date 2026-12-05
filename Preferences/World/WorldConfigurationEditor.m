//
//  WorldConfigurationEditor.m
//  Atlantis
//
//  Created by Rachel Blackman on 3/10/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import "WorldConfigurationEditor.h"
#import "RDAtlantisMainController.h"
#import "WorldConfigurationTab.h"
#import <objc/message.h>

@implementation WorldConfigurationEditor

- (id) initWithGlobalWorld
{
    self = [super init];
    if (self) {
        _rdPrefs = [[[RDAtlantisMainController controller] globalWorld] retain];
        _rdCharacter = nil;
            
        _rdConfigTabView = [[NSTabView alloc] initWithFrame:NSMakeRect(0,0,300,400)];
        [_rdConfigTabView setTabViewType:NSTopTabsBezelBorder];
        [_rdConfigTabView setAutoresizingMask:(NSViewHeightSizable | NSViewWidthSizable)];
        [_rdConfigTabView setAutoresizesSubviews:YES];
        [_rdConfigTabView setDelegate:self];
        
        _rdConfigPages = [[NSMutableArray alloc] init];
        
        NSArray *tabClasses = [[RDAtlantisMainController controller] configTabs];
        
        NSEnumerator *tabEnum = [tabClasses objectEnumerator];
        Class tabWalk;
        
        int (*SendReturningInt)(id, SEL) = (int (*)(id, SEL)) objc_msgSend;
        
        while (tabWalk = [tabEnum nextObject]) {
            int result = SendReturningInt(tabWalk, @selector(globalTab));
            if (result) {        
                WorldConfigurationTab *tab = [[tabWalk alloc] initWithWorld:_rdPrefs forCharacter:nil];
                [_rdConfigPages addObject:tab];
                [tab release];
                
                NSString *tabName = [tab configTabName];
                NSView *tabView = [tab configTabView];
                
                NSTabViewItem *item = [[NSTabViewItem alloc] initWithIdentifier:tabName];
                [item setLabel:tabName];
                [item setView:tabView];
                [_rdConfigTabView addTabViewItem:item];
                [item release];
            }
        }
    }
    return self;
}

- (id) initWithWorld:(RDAtlantisWorldPreferences *)world forCharacter:(NSString *) character
{
    self = [super init];
    if (self) {
        _rdPrefs = [world retain];
        if (character)
            _rdCharacter = [character retain];
        else
            _rdCharacter = nil;
            
        _rdConfigPages = [[NSMutableArray alloc] init];

        _rdConfigTabView = [[NSTabView alloc] initWithFrame:NSMakeRect(0,0,300,400)];
        [_rdConfigTabView setTabViewType:NSTopTabsBezelBorder];
        [_rdConfigTabView setAutoresizingMask:(NSViewHeightSizable | NSViewWidthSizable)];
        [_rdConfigTabView setAutoresizesSubviews:YES];
        [_rdConfigTabView setDelegate:self];
        
        NSArray *tabClasses = [[RDAtlantisMainController controller] configTabs];
        
        NSEnumerator *tabEnum = [tabClasses objectEnumerator];
        Class tabWalk;
        
        while (tabWalk = [tabEnum nextObject]) {
            WorldConfigurationTab *tab = [[tabWalk alloc] initWithWorld:world forCharacter:character];
            [_rdConfigPages addObject:tab];
            [tab release];
            
            NSString *tabName = [tab configTabName];
            NSView *tabView = [tab configTabView];
            
            NSTabViewItem *item = [[NSTabViewItem alloc] initWithIdentifier:tabName];
            [item setLabel:tabName];
            [item setView:tabView];
            [_rdConfigTabView addTabViewItem:item];
            [item release];
        }
    }
    return self;
}

- (void) dealloc
{
    [self finishEditing];
    [super dealloc];
}

- (void) finishEditing
{
    [_rdConfigTabView setDelegate:nil];
    [self commitAll];
    for (WorldConfigurationTab *tab in _rdConfigPages) {
        [tab finishEditing];
    }
    [_rdConfigPages removeAllObjects];
    [_rdConfigPages release];
    _rdConfigPages = nil;
    [_rdConfigTabView release];
    _rdConfigTabView = nil;
    [_rdCharacter release];
    _rdCharacter = nil;
    [_rdPrefs release];
    _rdPrefs = nil;
}

- (void) commitAll
{
    [_rdPrefs beginSyncUpdate];
    for (WorldConfigurationTab *tab in _rdConfigPages) {
        [tab finalCommit];
    }
    [_rdPrefs endSyncUpdate];
}

- (NSView *) configView
{
    return _rdConfigTabView;
}

- (BOOL)tabView:(NSTabView *)tabView shouldSelectTabViewItem:(NSTabViewItem *)tabViewItem
{
    NSTabViewItem *selected = [_rdConfigTabView selectedTabViewItem];
    if (!selected) {
        return YES;
    }

    NSInteger position = [_rdConfigTabView indexOfTabViewItem:selected];
    if (position >= 0 && (NSUInteger)position < [_rdConfigPages count]) {
        WorldConfigurationTab *tab = [_rdConfigPages objectAtIndex:position];
        if (tab) {
            // Defer updates until the tab has saved every field, as commitAll
            // does, so its own saves cannot reload fields it has yet to save.
            [_rdPrefs beginSyncUpdate];
            [tab finalCommit];
            [_rdPrefs endSyncUpdate];
        }
    }
    
    return YES;
}

@end
