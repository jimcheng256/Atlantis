//
//  WorldNotesView.m
//  Atlantis
//
//  Created by Rachel Blackman on 7/3/07.
//  Copyright 2007 Riverdark Studios. All rights reserved.
//

#import "WorldNotesView.h"

static NSImage *s_notebookImage = nil;

@implementation WorldNotesView {
    NSArray *_nibObjects;
}

- (id) initForWorld:(RDAtlantisWorldInstance *)world
{
    self = [super init];
    if (!self)
        return nil;

    _rdWorld = world;
    _rdPath = [[NSString alloc] initWithFormat:@"%@:Notepad", [world basePath]];
    _rdUID = [[NSString alloc] initWithFormat:@"Atlantis.notepad:%@", _rdPath];

    NSArray *objects = nil;
    if (![[NSBundle mainBundle] loadNibNamed:@"WorldNotepad" owner:self topLevelObjects:&objects]) {
        [self release];
        return nil;
    }

    _nibObjects = [objects retain];
    NSFont *font = [NSFont userFixedPitchFontOfSize:11.0f];
    NSDictionary *attributes = @{ NSFontAttributeName: font };
    NSString *notes = [[world preferences] preferenceForKey:@"atlantis.notes.default"
                                              withCharacter:[world character] fallback:NO];
    NSAttributedString *text = [[[NSAttributedString alloc] initWithString:notes ?: @""
                                                                attributes:attributes] autorelease];
    [[_rdNotesText textStorage] setAttributedString:text];
    [_rdNotesText setFont:font];
    [_rdNotesText setDelegate:self];
    [[RDNestedViewManager manager] addView:self];
    return self;
}

- (void) dealloc
{
    [_rdNotesText setDelegate:nil];
    [_nibObjects release];
    [_rdPath release];
    [_rdUID release];
    [super dealloc];
}

#pragma mark Nested View Protocol

- (NSView *) view
{
    return _rdNotesView;
}

- (NSString *) viewUID
{
    return _rdUID;
}

- (NSString *) viewPath
{
    return _rdPath;
}

- (NSString *) viewName
{
    return @"Notepad";
}

- (NSUInteger) viewWeight
{
    return 0;
}

- (NSImage *) viewIcon
{
    if (!s_notebookImage) {
        s_notebookImage = [[NSImage alloc] initByReferencingFile:[[NSBundle mainBundle] pathForImageResource:@"notebook"]];
    }
    return s_notebookImage;
}

extern int compareViews(id view1, id view2, void *context);

- (BOOL) addSubview:(id <RDNestedViewDescriptor>) aView
{
    return NO;
}

- (BOOL) removeSubview:(id <RDNestedViewDescriptor>) aView
{
    return NO;
}

- (void) sortSubviews
{
    // Do nothing
}

- (NSArray *) subviewDescriptors
{
    return nil;
}

- (BOOL) isFolder
{
    return NO;
}

- (BOOL) isLive
{
    return NO;
}

- (BOOL) isLiveSelf
{
    return NO;
}

- (void) saveNotes
{
    NSString *notes = [[_rdNotesText string] copy];
    [[_rdWorld preferences] setPreference:notes forKey:@"atlantis.notes.default"
                            withCharacter:[_rdWorld character]];
    [notes release];
}

- (void) close
{
    [self saveNotes];
    [_rdNotesText setDelegate:nil];
    RDAtlantisWorldInstance *world = _rdWorld;
    _rdWorld = nil;
    [world notesClose];
}

- (NSString *) closeInfoString
{
    return @"";
}

- (void)textDidEndEditing:(NSNotification *)notification
{
    [self saveNotes];
}

- (void) viewWasFocused
{
}

- (void) viewWasUnfocused
{
    [self saveNotes];
}

@end
