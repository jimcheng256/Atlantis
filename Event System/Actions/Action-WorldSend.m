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

    // #107: split the typed text before expanding variables, so a semicolon
    // in a value, such as server text in %{regexp.N}, can't add commands.
    NSArray *parts = _rdSplitLines ? [_rdString componentsSeparatedByString:@";"] : @[ _rdString ];
    for (NSString *part in parts) {
        NSString *expanded = [part expandWithDataIn:[state data]];
        // A typed part has no semicolon, so one here came from a variable.
        // Versions before #107 split it into separate commands.
        if (_rdSplitLines && [expanded containsString:@";"]) {
            [self warnAboutVariableSemicolonsIn:part forState:state];
        }
        [state textToWorld:expanded];
    }

    return NO;
}

// Names the variables in `part` whose values contain a semicolon.
- (void) warnAboutVariableSemicolonsIn:(NSString *) part forState:(AtlantisState *) state
{
    NSMutableArray *names = [NSMutableArray array];
    NSCharacterSet *endSet = [NSCharacterSet characterSetWithCharactersInString:@"}:"];
    NSUInteger position = 0;
    while (position < [part length]) {
        NSRange start = [part rangeOfString:@"%{" options:0 range:NSMakeRange(position, [part length] - position)];
        if (start.location == NSNotFound)
            break;
        NSUInteger nameStart = NSMaxRange(start);
        NSRange end = [part rangeOfCharacterFromSet:endSet options:0 range:NSMakeRange(nameStart, [part length] - nameStart)];
        if (end.location == NSNotFound)
            break;
        NSString *name = [part substringWithRange:NSMakeRange(nameStart, end.location - nameStart)];
        NSString *value = [[NSString stringWithFormat:@"%%{%@}", name] expandWithDataIn:[state data]];
        if ([value containsString:@";"] && ![names containsObject:name])
            [names addObject:name];
        position = NSMaxRange(end);
    }

    NSString *source = [names count]
        ? [NSString stringWithFormat:@"the value of %@", [names componentsJoinedByString:@", "]]
        : @"a variable's value";
    [self warnAboutConfiguration:[NSString stringWithFormat:
        @"Send Text sent a semicolon from %@ as part of one line. Semicolons in variable values no longer split commands; type the semicolon in the action's text to split there.",
        source] forState:state];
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
