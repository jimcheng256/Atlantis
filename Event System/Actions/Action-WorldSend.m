//
//  Action-WorldSend.m
//  Atlantis
//
//  Created by Rachel Blackman on 3/1/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import "Action-WorldSend.h"
#import "RDAtlantisWorldInstance.h"
#import "AtlantisState.h"
#import "NSStringExtensions.h"

@implementation Action_WorldSend {
    BOOL _textEdited;
}

#pragma mark Initialization

- (id) init
{
    self = [super init];
    if (self) {
        _rdString = @"";
    }
    return self;
}

- (id) initWithString:(NSString *) string
{
    self = [self init];
    if (self) {
        _rdString = [[string copyWithZone:nil] retain];
    }
    return self;
}

- (void) dealloc
{
    [_rdString release];
    [super dealloc];
}

- (id) initWithCoder:(NSCoder *) coder
{
    self = [super initWithCoder:coder];
    if (self) {
        // #97: blank text sends a blank line. Actions saved by older versions
        // can have none, and those send nothing until someone edits the field.
        _rdString = [[coder decodeObjectForKey:@"action.text"] retain];
        if ([coder containsValueForKey:@"action.splitline"]) {
            _rdSplitLines = [coder decodeBoolForKey:@"action.splitline"];
        }
        else {
            _rdSplitLines = YES;
        }
    }
    return self;
}

- (void) encodeWithCoder:(NSCoder *) coder;
{
    [super encodeWithCoder:coder];
    [coder encodeObject:_rdString forKey:@"action.text"];
    [coder encodeBool:_rdSplitLines forKey:@"action.splitline"];
}


#pragma mark Action Implementation

+ (NSString *) actionName
{
    // TODO: Localize
    return @"Connection: Send Text";
}

+ (NSString *) actionDescription
{
    // TODO: Localize
    return @"Send specific text to the active connection.";
}

- (NSString *) actionDescription
{
    // TODO: Localize
    NSString *result = [NSString stringWithFormat:@"Send '%@' to the active connection.",
                        _rdString ? _rdString : @""];
                        
    return result;
}

+ (NSNumber *) validForType:(AtlantisEventType) type
{
    if ((type == AtlantisTypeUI) || (type == AtlantisTypeEvent) || (type == AtlantisTypeAlias))
        return [NSNumber numberWithBool:YES];
        
    return [NSNumber numberWithBool:NO];
}

- (BOOL) executeForState:(AtlantisState *) state
{
    if (![[state world] isConnected] || !_rdString)
        return NO;

    NSString *newString = [_rdString expandWithDataIn:[state data]];

    if (_rdSplitLines) {
        NSArray *newCommand = [newString componentsSeparatedByString:@";"];
        NSEnumerator *commandEnum = [newCommand objectEnumerator];
        NSString *walk;
        
        while (walk = [commandEnum nextObject]) {
            [state textToWorld:walk];
        }
    }
    else {
        [state textToWorld:newString];
    }
    
    return NO;
}

#pragma mark Configuration Glue

- (void) updateBlankTextNote
{
    BOOL unset = !_rdString && !_textEdited;
    [_rdBlankTextNote setStringValue:unset
        ? NSLocalizedString(@"No text is set, so this action sends nothing.", nil)
        : NSLocalizedString(@"With no text, this sends a blank line.", nil)];
    [_rdBlankTextNote setHidden:[[_rdActualText stringValue] length] > 0];
}

- (NSView *) actionConfigurationView
{
    if (!_rdInternalConfigurationView) {
        [[NSBundle mainBundle] loadNibNamed:@"ActionConf_SendText" owner:self topLevelObjects:nil];
    }
    
    [_rdActualText setDelegate:self];
    
    if (_rdString)
        [_rdActualText setStringValue:_rdString];
    else
        [_rdActualText setStringValue:@""];
    
    _rdSplitLineToggle.state = _rdSplitLines ? NSControlStateValueOn : NSControlStateValueOff;
    _textEdited = NO;
    [self updateBlankTextNote];
    
    return _rdInternalConfigurationView;
}

- (void) controlTextDidChange:(NSNotification *) notification
{
    _textEdited = YES;
    [self updateBlankTextNote];
}

- (void) controlTextDidEndEditing:(NSNotification *) notification
{
    // AppKit ends editing when the user only tabs through the field.
    // That mustn't make an action with no text start sending blank lines.
    NSString *text = [_rdActualText stringValue];
    if (_textEdited || _rdString || [text length]) {
        [_rdString release];
        _rdString = [text copy];
    }
    _textEdited = NO;
    [self updateBlankTextNote];
}

- (void) lineSplitToggled:(id)sender
{
    _rdSplitLines = (_rdSplitLineToggle.state == NSControlStateValueOn);
}


@end
