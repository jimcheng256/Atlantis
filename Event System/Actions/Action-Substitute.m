//
//  Action-Substitute.m
//  Atlantis
//
//  Created by Rachel Blackman on 9/9/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import "Action-Substitute.h"
#import <OgreKit/OgreKit.h>
#import "NSStringExtensions.h"
#import "AtlantisState.h"


@implementation Action_Substitute {
    NSArray *_configurationNibObjects;
    BOOL _loadedWithoutReplacement;
    BOOL _replacementEdited;
}


#pragma mark Initialization

- (id) init
{
    self = [super init];
    if (self) {
        _rdReplaceWith = @"";
        _rdRegister = 0;
    }
    return self;
}

- (void) dealloc
{
    [_rdRegisterField setDelegate:nil];
    [_rdSubstitutionField setDelegate:nil];
    [_configurationNibObjects release];
    [_rdReplaceWith release];
    [super dealloc];
}

- (id) initWithCoder:(NSCoder *) coder
{
    self = [super initWithCoder:coder];
    if (self) {
        _rdReplaceWith = [[coder decodeObjectForKey:@"action.substitution"] retain];
        _loadedWithoutReplacement = !_rdReplaceWith;
        _rdRegister = [coder decodeIntForKey:@"action.register"];
    }
    return self;
}

- (void) encodeWithCoder:(NSCoder *) coder;
{
    [super encodeWithCoder:coder];
    [coder encodeObject:[self replacement] forKey:@"action.substitution"];
    [coder encodeInt:_rdRegister forKey:@"action.register"];
}

#pragma mark Replacement

// #82: a blank replacement deletes the register's text. Actions saved before
// that was fixed can have no replacement, which used to throw. Those stay
// unset, and do nothing, until someone edits the field. The event editor
// creates actions without calling -init (#12), so a new action's replacement
// can also be nil here.
- (NSString *) replacement
{
    if (!_rdReplaceWith && !_loadedWithoutReplacement)
        return @"";
    return _rdReplaceWith;
}

#pragma mark Action Implementation

+ (NSString *) actionName
{
    // TODO: Localize
    return @"Text: Replace Regexp Register With";
}

+ (NSString *) actionDescription
{
    // TODO: Localize
    return @"Replace the contents of a register in the last Regexp match with a given string.";
}

- (NSString *) actionDescription
{
    // TODO: Localize
    NSString *result = [NSString stringWithFormat:@"Replace register '%d' with '%@'.",
                        _rdRegister, _rdReplaceWith ? _rdReplaceWith : @""];
                        
    return result;
}

+ (NSNumber *) validForType:(AtlantisEventType) type
{
    if (type == AtlantisTypeEvent)
        return [NSNumber numberWithBool:YES];
        
    return [NSNumber numberWithBool:NO];
}

- (BOOL) executeForState:(AtlantisState *) state
{
    NSString *newString = [[self replacement] expandWithDataIn:[state data]];

    OGRegularExpressionMatch *regMatch = [state extraDataForKey:@"RDRegexpMatchInternalData"];
    if (regMatch) {
        NSRange matchRange = [regMatch rangeOfSubstringAtIndex:_rdRegister];
        if (matchRange.location != NSNotFound && !newString) {
            [self warnAboutConfiguration:@"Replace Regexp Register skipped: the action has no replacement text. Edit it in the event editor to set one." forState:state];
        }
        else if (matchRange.location != NSNotFound) {
            [[state stringData] replaceCharactersInRange:matchRange withString:newString];
        }
    }

    return NO;
}

#pragma mark Configuration Glue

- (void) updateReplacementNote
{
    BOOL unset = ![self replacement] && !_replacementEdited;
    [_rdReplacementNote setStringValue:unset
        ? NSLocalizedString(@"No replacement is set, so this action does nothing.", nil)
        : NSLocalizedString(@"An empty string will delete the text.", nil)];
    [_rdReplacementNote setHidden:[[_rdSubstitutionField stringValue] length] > 0];
}

- (NSView *) actionConfigurationView
{
    if (!_rdInternalConfigurationView) {
        NSArray *objects = nil;
        if (![[NSBundle mainBundle] loadNibNamed:@"ActionConf_Substitution" owner:self topLevelObjects:&objects])
            return nil;
        _configurationNibObjects = [objects retain];
    }
    
    [_rdRegisterField setDelegate:self];
    [_rdSubstitutionField setDelegate:self];
    
    if (_rdReplaceWith)
        [_rdSubstitutionField setStringValue:_rdReplaceWith];
    else
        [_rdSubstitutionField setStringValue:@""];

    [_rdRegisterField setIntValue:_rdRegister];
    _replacementEdited = NO;
    [self updateReplacementNote];
    
    return _rdInternalConfigurationView;
}

- (void) controlTextDidChange:(NSNotification *) notification
{
    if ([notification object] == _rdSubstitutionField) {
        _replacementEdited = YES;
        [self updateReplacementNote];
    }
}

- (void) controlTextDidEndEditing:(NSNotification *) notification
{
    if ([notification object] == _rdRegisterField) {
        _rdRegister = [_rdRegisterField intValue];
    }
    else if ([notification object] == _rdSubstitutionField) {
        // AppKit ends editing when the user only tabs through the field.
        // That mustn't turn an unset replacement into a deletion.
        NSString *text = [_rdSubstitutionField stringValue];
        if (_replacementEdited || [self replacement] || [text length]) {
            [_rdReplaceWith release];
            _rdReplaceWith = [text copy];
            _loadedWithoutReplacement = NO;
        }
        _replacementEdited = NO;
        [self updateReplacementNote];
    }
}


@end
