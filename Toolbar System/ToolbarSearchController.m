//
//  ToolbarSearchController.m
//  Atlantis
//
//  Created by Rachel Blackman on 7/28/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import "ToolbarSearchController.h"
#import <Lemuria/Lemuria.h>
#import "RDAtlantisSpawn.h"

NSMenu *g_searchMenu = nil;

@implementation ToolbarSearchController

- (id) init
{
    self = [super init];
    if (self) {
        if ([NSBundle loadNibNamed:@"ToolbarSearch" owner:self]) {
            if (!g_searchMenu) {
                g_searchMenu = [[NSMenu alloc] initWithTitle:@"Search Menu"];

                NSMenuItem *item1, *item2;
                // TODO: Localize
                item1 = [[NSMenuItem alloc] initWithTitle:@"Recents" action:@selector(limitOne:) keyEquivalent:@""];
                [item1 setTag:NSSearchFieldRecentsMenuItemTag];
                [g_searchMenu insertItem:item1 atIndex:0];
            
                [g_searchMenu insertItem:[NSMenuItem separatorItem] atIndex:1];
            
                item2 = [[NSMenuItem alloc] initWithTitle:@"Clear" action:@selector(limitTwo:) keyEquivalent:@""];
                [item2 setTag:NSSearchFieldClearRecentsMenuItemTag];
                [g_searchMenu insertItem:item2 atIndex:2];
//                [item1 autorelease];
//                [item2 autorelease];
            }
            [[_rdSearchField cell] setSearchMenuTemplate:g_searchMenu];    
            
            [_rdSearchField setDelegate:self];
            [_rdSearchField setRequireEnterCommit:YES];
            [[[_rdSearchField cell] cancelButtonCell] setTarget:self];
            [[[_rdSearchField cell] cancelButtonCell] setAction:@selector(cancelButtonClicked:)];
        }    
    }
    return self;
}

- (void) dealloc
{
    [_rdSearchField setDelegate:nil];
    [[[_rdSearchField cell] cancelButtonCell] setTarget:nil];
    // The legacy nib loader transfers ownership of the top-level view.
    [_rdSearchView release];
    [super dealloc];
}

- (NSView *) contentView
{
    return _rdSearchView;
}

- (RDAtlantisSpawn *) selectedSpawnInSearchWindow
{
    NSWindow *window = [_rdSearchField window];
    if (![window isKindOfClass:[RDNestedViewWindow class]]) {
        return nil;
    }

    RDNestedViewWindow *searchWindow = (RDNestedViewWindow *)window;
    id <RDNestedViewDescriptor> selected = [[searchWindow displayView] selectedView];
    if ([(NSObject *)selected isKindOfClass:[RDAtlantisSpawn class]]) {
        return (RDAtlantisSpawn *)selected;
    }
    return nil;
}

- (void) cancelButtonClicked:(id) sender
{
    RDAtlantisSpawn *spawn = [self selectedSpawnInSearchWindow];
    if (spawn) {
        [spawn clearSearchString:self];
        [_rdSearchField setStringValue:@""];
    }
}

- (BOOL)control:(NSControl *)control textView:(NSTextView *)textView doCommandBySelector:(SEL)command
{
    if (control != _rdSearchField || ![_rdSearchField requireEnterCommit] ||
        command != @selector(insertNewline:)) {
        return NO;
    }

    [[self selectedSpawnInSearchWindow] searchForString:_rdSearchField];
    return YES;
}

@end
