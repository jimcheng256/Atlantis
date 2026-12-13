//
//  Action-TextSpawn.m
//  Atlantis
//
//  Created by Rachel Blackman on 3/26/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import "Action-TextSpawn.h"
#import "AtlantisState.h"
#import "RDAtlantisSpawn.h"
#import "NSStringExtensions.h"

@implementation Action_TextSpawn {
    NSArray *_configurationNibObjects;
    BOOL _destinationEdited;
}

- (id) init
{
    self = [super init];
    if (self) {
        // With no destination the action does nothing. An empty one is the
        // main spawn, so a half-configured Move mustn't start with that (#97).
        _rdSpawnPath = nil;
        _rdCopyText = YES;
    }
    return self;
}

- (void) dealloc
{
    [_rdSpawnPathField setDelegate:nil];
    [_rdCopyTextButton setTarget:nil];
    [_rdCopyTextButton setAction:NULL];
    [_configurationNibObjects release];
    [_rdSpawnPath release];
    [super dealloc];
}

- (id) initWithCoder:(NSCoder *) coder
{
    self = [super initWithCoder:coder];
    if (self) {
        _rdSpawnPath = [[coder decodeObjectForKey:@"action.spawnPath"] retain];
        _rdCopyText = [coder decodeBoolForKey:@"action.copy"];
    }
    return self;
}

- (void) encodeWithCoder:(NSCoder *) coder;
{
    [super encodeWithCoder:coder];
    [coder encodeObject:_rdSpawnPath forKey:@"action.spawnPath"];
    [coder encodeBool:_rdCopyText forKey:@"action.copy"];
}


#pragma mark Action Implementation

+ (NSString *) actionName
{
    // TODO: Localize
    return @"Text: Copy or Move to Spawn";
}

+ (NSString *) actionDescription
{
    // TODO: Localize
    return @"Copy or move text to another spawn.";
}

+ (NSNumber *) validForType:(AtlantisEventType) type
{
    if (type == AtlantisTypeEvent)
        return [NSNumber numberWithBool:YES];
        
    return [NSNumber numberWithBool:NO];
}

- (BOOL) executeForState:(AtlantisState *) state
{
    NSArray *tempArray;
    NSMutableArray *workArray;
    
    NSRange effRange;
    NSDictionary *attrs;
    
    if (![[state stringData] length])
        return NO;

    NSString *expandPath = [_rdSpawnPath expandWithDataIn:[state data]];
    if (!expandPath) {
        [self warnAboutConfiguration:@"Copy or Move to Spawn skipped: the action has no destination. Edit it in the event editor to set one." forState:state];
        return NO;
    }
    
    attrs = [[state stringData] attributesAtIndex:0 effectiveRange:&effRange];
    tempArray = [attrs objectForKey:@"RDExtraSpawns"];
    // Changing the line can release attrs, so read everything from it first.
    NSArray *copies = [([attrs objectForKey:@"RDCopiedSpawns"] ?: @[]) arrayByAddingObject:expandPath];
    
    if (tempArray) {
        workArray = [tempArray mutableCopy];
    }
    else {
        workArray = [[NSMutableArray alloc] init];
    }

    [workArray addObject:expandPath];
    
    NSUInteger stringLen = [[state stringData] length];
    effRange = NSMakeRange(0,stringLen);
    
    [[state stringData] addAttribute:@"RDExtraSpawns" value:[NSArray arrayWithArray:workArray] range:effRange];
    if (_rdCopyText) {
        // The line's own spawn isn't known until its spawn patterns run, so
        // the world skips a copy that turns out to go there (#97).
        [[state stringData] addAttribute:@"RDCopiedSpawns" value:copies range:effRange];
    }
    [[state stringData] addAttribute:@"RDExtraSpawnMove" value:[NSNumber numberWithBool:!_rdCopyText] range:effRange];

    [workArray release];

    return NO;
}

#pragma mark Configuration Glue

- (void) updateDestinationNote
{
    BOOL unset = !_rdSpawnPath && !_destinationEdited;
    [_rdDestinationNote setStringValue:unset
        ? NSLocalizedString(@"No destination is set, so this action does nothing.", nil)
        : NSLocalizedString(@"An empty destination is the world's main spawn.", nil)];
    [_rdDestinationNote setHidden:[[_rdSpawnPathField stringValue] length] > 0];
}

- (NSView *) actionConfigurationView
{
    if (!_rdInternalConfigurationView) {
        NSArray *objects = nil;
        if (![[NSBundle mainBundle] loadNibNamed:@"ActionConf_TextSpawn" owner:self topLevelObjects:&objects])
            return nil;
        _configurationNibObjects = [objects retain];
    }
    
    [_rdSpawnPathField setDelegate:self];
    
    if (_rdSpawnPath)
        [_rdSpawnPathField setStringValue:_rdSpawnPath];
    else
        [_rdSpawnPathField setStringValue:@""];

    if (_rdCopyText)
        [_rdCopyTextButton selectItemAtIndex:0];
    else
        [_rdCopyTextButton selectItemAtIndex:1];
    
    _destinationEdited = NO;
    [self updateDestinationNote];

    return _rdInternalConfigurationView;
}

- (void) controlTextDidChange:(NSNotification *) notification
{
    _destinationEdited = YES;
    [self updateDestinationNote];
}

- (void) controlTextDidEndEditing:(NSNotification *) notification
{
    // AppKit ends editing when the user only tabs through the field.
    // That mustn't turn an unset destination into the main spawn.
    NSString *path = [_rdSpawnPathField stringValue];
    if (_destinationEdited || _rdSpawnPath || [path length]) {
        [_rdSpawnPath release];
        _rdSpawnPath = [path copy];
    }
    _destinationEdited = NO;
    [self updateDestinationNote];
}

- (void) copyMoveChanged:(id) sender
{
    NSInteger selected = [_rdCopyTextButton indexOfSelectedItem];
    
    if (selected == 0)
        _rdCopyText = YES;
    else
        _rdCopyText = NO;
}



@end
