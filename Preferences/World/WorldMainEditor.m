//
//  WorldMainEditor.m
//  Atlantis
//
//  Created by Rachel Blackman on 3/10/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import "WorldMainEditor.h"


@implementation WorldMainEditor

- (id) initWithWorld:(RDAtlantisWorldPreferences *)prefs forCharacter:(NSString *) character
{
    self = [super initWithWorld:prefs forCharacter:character];
    if (self) {
        [self loadConfigurationNibNamed:@"WorldConf_Main"];
        [_rdHostName setDelegate:self];
        [_rdHostPort setDelegate:self];
        [_rdCharacterInternal setDelegate:self];
        [_rdCharacterName setDelegate:self];
        [_rdCharacterPass setDelegate:self];
        [_rdWorldName setDelegate:self];

        NSNumber *keepaliveDisabled = [prefs preferenceForKey:@"atlantis.network.blockNop" withCharacter:[self character] fallback:NO];
        if (keepaliveDisabled) {
            if ([keepaliveDisabled boolValue]) {
                [prefs setPreference:[NSNumber numberWithInt:3] forKey:@"atlantis.network.keepalive" withCharacter:[self character]];
                [prefs removePreferenceForKey:@"atlantis.network.blockNop" withCharacter:[self character]];
            }
        }
        
        [self worldWasUpdated:nil];
    }
    return self;
}

- (void) dealloc
{
    [_rdHostName setDelegate:nil];
    [_rdHostPort setDelegate:nil];
    [_rdCharacterInternal setDelegate:nil];
    [_rdCharacterName setDelegate:nil];
    [_rdCharacterPass setDelegate:nil];
    [_rdWorldName setDelegate:nil];
    [super dealloc];
}

- (NSString *) configTabName
{
    return @"Main";
}

- (NSView *) configTabView
{
    return _rdConfigView;
}

- (void) controlTextDidEndEditing:(NSNotification *)notification
{
    NSString *result;

    if ([notification object] == _rdWorldName) {
        result = [_rdWorldName stringValue];
        
        if (result && [result length]) {
            [[self preferences] setPreference:[NSString stringWithString:result] forKey:@"atlantis.world.name" withCharacter:[self character]];
        }
        else {
            // DO NOT DELETE THE WORLD NAME FOR REAL WORLDS!
            if ([self character])
                [[self preferences] removePreferenceForKey:@"atlantis.world.name" withCharacter:[self character]];
            else
                [_rdWorldName setStringValue:[[self preferences] preferenceForKey:@"atlantis.world.name" withCharacter:nil]];
        }
    }
/*    else if ([notification object] == _rdDisplayAs) {
        result = [_rdDisplayAs stringValue];
        
        if (result && [result length]) {
            [[self preferences] setPreference:[NSString stringWithString:result] forKey:@"atlantis.world.displayName" withCharacter:[self character]];
        }            
        else {
            [[self preferences] removePreferenceForKey:@"atlantis.world.displayAs" withCharacter:[self character]];
        }
    } */
    else if ([notification object] == _rdCharacterInternal) {
        result = [_rdCharacterInternal stringValue];
        
        if (result && [result length] && [self character] && ![result isEqualToString:[self character]]) {
            // #119: the world refuses a name that's in use.
            if ([[self preferences] hasCharacter:result]) {
                NSBeep();
                [_rdCharacterInternal setStringValue:[self character]];
            }
            else {
                [[self preferences] renameCharacter:[self character] to:result];
            }
        }
    }
    else if ([notification object] == _rdHostName) {
        result = [_rdHostName stringValue];
        
        if (result && [result length]) {
            [[self preferences] setPreference:[NSString stringWithString:result] forKey:@"atlantis.world.host" withCharacter:[self character]];
        }        
        else {
            [[self preferences] removePreferenceForKey:@"atlantis.world.host" withCharacter:[self character]];
        }
    }
    else if ([notification object] == _rdHostPort) {
        int numResult = [_rdHostPort intValue];
        
        if (numResult > 0) {
            [[self preferences] setPreference:[NSNumber numberWithInt:numResult] forKey:@"atlantis.world.port" withCharacter:[self character]];
            [_rdHostSSL setEnabled:YES];
            [_rdKeepaliveLogic setEnabled:YES];
        }            
        else {
            [[self preferences] removePreferenceForKey:@"atlantis.world.port" withCharacter:[self character]];
            [[self preferences] removePreferenceForKey:@"atlantis.world.ssl" withCharacter:[self character]];
            [_rdHostSSL setEnabled:NO];
            [_rdKeepaliveLogic setEnabled:NO];
        }
    }
    else if ([notification object] == _rdCharacterName) {
        result = [_rdCharacterName stringValue];
        
        if (result && [result length]) {
            [[self preferences] setPreference:[NSString stringWithString:result] forKey:@"atlantis.world.character" withCharacter:[self character]];
        }            
        else {
            [[self preferences] removePreferenceForKey:@"atlantis.world.character" withCharacter:[self character]];
        }
    }
    else if ([notification object] == _rdCharacterPass) {
        result = [_rdCharacterPass stringValue];
        
        if (result && [result length]) {
            [[self preferences] setPreference:[NSString stringWithString:result] forKey:@"atlantis.world.password" withCharacter:[self character]];
        }            
        else {
            [[self preferences] removePreferenceForKey:@"atlantis.world.password" withCharacter:[self character]];
        }
    }
}

- (void) saveAutoconnectSelection
{
    BOOL enabled = [_rdAutoconnect state] == NSControlStateValueOn;
    NSInteger selected = [_rdAutopicker indexOfSelectedItem];
    if (enabled && selected != 0 && selected != 1)
        return;

    [[self preferences] setPreference:[NSNumber numberWithBool:(enabled && selected == 1)] forKey:@"atlantis.world.autoconnect" withCharacter:[self character]];
    if (!enabled || selected == 0) {
        [[self preferences] setPreference:@(enabled) forKey:@"atlantis.world.autoopen" withCharacter:[self character]];
    }
}

- (void) autoconnectTypeChanged:(id) sender
{
    if ([_rdAutoconnect state] == NSControlStateValueOn) {
        [[self preferences] beginBulk];
        [self saveAutoconnectSelection];
        [[self preferences] endBulk];
    }
}

- (void) hostSSLChanged:(id) sender
{
    if ([_rdHostSSL state] == NSControlStateValueOn) {
        [[self preferences] setPreference:[NSNumber numberWithBool:YES] forKey:@"atlantis.world.ssl" withCharacter:[self character]];
    }
    else {
        [[self preferences] setPreference:[NSNumber numberWithBool:NO] forKey:@"atlantis.world.ssl" withCharacter:[self character]];    
    }
}

- (void) keepaliveChanged:(id) sender
{
    if ([self character]) {
        // #76: characters use their world's setting, and their menu is
        // disabled. A saved value is a copy made by an older version.
        [[self preferences] removePreferenceForKey:@"atlantis.network.keepalive" withCharacter:[self character]];
        return;
    }
    NSInteger keepaliveType = [_rdKeepaliveLogic indexOfSelectedItem];
    if (keepaliveType >= 0 && keepaliveType < [_rdKeepaliveLogic numberOfItems]) {
        [[self preferences] setPreference:@(keepaliveType) forKey:@"atlantis.network.keepalive" withCharacter:nil];
    }
}

// #28: a world-wide setting, saved when clicked rather than by finalCommit.
- (void) mcpLegacyEditChanged:(id) sender
{
    BOOL allowed = [_rdMcpLegacyEdit state] == NSControlStateValueOn;
    [[self preferences] setPreference:@(allowed) forKey:@"atlantis.mcp.legacyEdit" withCharacter:nil];
}

- (void) autoconnectChanged:(id) sender
{
    [[self preferences] beginBulk];
    [_rdAutopicker setEnabled:([_rdAutoconnect state] == NSControlStateValueOn)];
    [self saveAutoconnectSelection];
    [[self preferences] endBulk];
}

- (NSInteger) saveServerTypeSelection
{
    if ([self character])
        return -1;

    NSInteger serverType = [_rdServerType indexOfItem:[_rdServerType selectedItem]];
    if (serverType < 0 || serverType >= [_rdServerType numberOfItems])
        return -1;

    [[self preferences] setPreference:@(serverType) forKey:@"atlantis.world.codebase" withCharacter:nil];
    return serverType;
}

- (void) finalCommit
{
    NSString *result;
    
    [[self preferences] beginBulk];
    
    result = [_rdWorldName stringValue];
    
    if (result && [result length]) {
        [[self preferences] setPreference:[NSString stringWithString:result] forKey:@"atlantis.world.name" withCharacter:[self character]];
    }            
    
    result = [_rdHostName stringValue];
    
    if (result && [result length]) {
        [[self preferences] setPreference:[NSString stringWithString:result] forKey:@"atlantis.world.host" withCharacter:[self character]];
    }        
    
    int numResult = [_rdHostPort intValue];
    
    if (numResult > 0) {
        [[self preferences] setPreference:[NSNumber numberWithInt:numResult] forKey:@"atlantis.world.port" withCharacter:[self character]];
    }            

    if ([_rdHostSSL isEnabled]) {
        [self hostSSLChanged:nil];
    }
    else {
        [[self preferences] removePreferenceForKey:@"atlantis.world.ssl" withCharacter:[self character]];
    }

    [self keepaliveChanged:nil];
        
    result = [_rdCharacterName stringValue];
    
    if (result && [result length]) {
        [[self preferences] setPreference:[NSString stringWithString:result] forKey:@"atlantis.world.character" withCharacter:[self character]];
    }
    
    result = [_rdCharacterPass stringValue];
    
    if (result && [result length]) {
        [[self preferences] setPreference:[NSString stringWithString:result] forKey:@"atlantis.world.password" withCharacter:[self character]];
    }            

    [self saveAutoconnectSelection];

    [self saveServerTypeSelection];

    [[self preferences] endBulk];    
}

- (IBAction) serverTypeChanged:(id) sender
{
    if ([self saveServerTypeSelection] == 1) {
        NSNumber *rootLines = [[self preferences] preferenceForKey:@"atlantis.mainview.lines" withCharacter:[self character] fallback:YES];
        if (!rootLines) {
            [[self preferences] setPreference:@500 forKey:@"atlantis.mainview.lines" withCharacter:nil];
        }
    }
}

- (void) characterWasUpdated:(NSNotification *)notification
{
    NSString *oldCharacter = [[notification userInfo] objectForKey:@"RDAtlantisCharacterOld"];

    BOOL update = NO;

    if ([self character] && [[self character] isEqualToString:oldCharacter]) {
        update = YES;
    }

    [super characterWasUpdated:notification];
    
    if (update) {
        [_rdCharacterInternal setStringValue:[self character]];
        [[_rdCharacterName cell] setPlaceholderString:[self character]];
    } 
}

- (void) worldWasUpdated:(NSNotification *)notification
{
    NSString *result = @"";
    
    NSDate *tempDate = [[self preferences] preferenceForKey:@"atlantis.stats.lastConnect" withCharacter:[self character] fallback:NO];

    if (tempDate) {
        result = [tempDate description];
    }

    [_rdLastConnected setStringValue:result];
    
    NSNumber *totalConnections = [[self preferences] preferenceForKey:@"atlantis.stats.totalConnections" withCharacter:[self character] fallback:NO];
    if (totalConnections) {
        result = [totalConnections description];
    }
    else {
        result = @"0";
    }
    
    [_rdTotalConnections setStringValue:result];
    
    NSNumber *numResult;
    NSNumber *numResult2;
    

    numResult = [[self preferences] preferenceForKey:@"atlantis.world.autoconnect" withCharacter:[self character] fallback:NO];
    numResult2 = [[self preferences] preferenceForKey:@"atlantis.world.autoopen" withCharacter:[self character] fallback:NO];
    if (numResult && [numResult boolValue]) {
        [_rdAutopicker setEnabled:YES];
        [_rdAutopicker selectItemAtIndex:1];
        [_rdAutoconnect setState:NSControlStateValueOn];
    }
    else if (numResult2 && [numResult2 boolValue]) {
        [_rdAutopicker setEnabled:YES];
        [_rdAutopicker selectItemAtIndex:0];
        [_rdAutoconnect setState:NSControlStateValueOn];
    }
    else {
        [_rdAutoconnect setState:NSControlStateValueOff];
        [_rdAutopicker setEnabled:NO];
    }
    
    // A character shows the setting it uses: its world's, or the default for all worlds.
    numResult = [[self preferences] preferenceForKey:@"atlantis.network.keepalive" withCharacter:nil
                                            fallback:([self character] != nil)];
    NSInteger keepaliveType = [numResult integerValue];
    NSInteger keepaliveCount = [_rdKeepaliveLogic numberOfItems];
    if (keepaliveCount > 0) {
        if (keepaliveType < 0 || keepaliveType >= keepaliveCount)
            keepaliveType = 0;
        [_rdKeepaliveLogic selectItemAtIndex:keepaliveType];
    }

    numResult = [[self preferences] preferenceForKey:@"atlantis.mcp.legacyEdit" withCharacter:nil fallback:NO];
    [_rdMcpLegacyEdit setState:[numResult boolValue] ? NSControlStateValueOn : NSControlStateValueOff];


    result = [[self preferences] preferenceForKey:@"atlantis.world.name" withCharacter:nil fallback:NO];
    if (result)
        [[_rdWorldName cell] setPlaceholderString:result];
    else
        [[_rdWorldName cell] setPlaceholderString:@""];

    result = [[self preferences] preferenceForKey:@"atlantis.world.name" withCharacter:[self character] fallback:NO];
    if (result)
        [_rdWorldName setStringValue:result];
    else
        [_rdWorldName setStringValue:@""];
    
    result = [[self preferences] preferenceForKey:@"atlantis.world.host" withCharacter:nil fallback:NO];
    if (result)
        [[_rdHostName cell] setPlaceholderString:result];
    else
        [[_rdHostName cell] setPlaceholderString:@""];
        
        
    result = [[self preferences] preferenceForKey:@"atlantis.world.host" withCharacter:[self character] fallback:NO];
    if (result)
        [_rdHostName setStringValue:result];
    else
        [_rdHostName setStringValue:@""];
    
    numResult = [[self preferences] preferenceForKey:@"atlantis.world.port" withCharacter:nil fallback:NO];
    if (numResult)
        [[_rdHostPort cell] setPlaceholderString:[numResult description]];
    else
        [[_rdHostPort cell] setPlaceholderString:@""];

    numResult = [[self preferences] preferenceForKey:@"atlantis.world.port" withCharacter:[self character] fallback:NO];
    if (numResult) {
        [_rdHostPort setStringValue:[numResult description]];
        [_rdHostSSL setEnabled:YES];

        numResult = [[self preferences] preferenceForKey:@"atlantis.world.ssl" withCharacter:[self character] fallback:YES];
        if (numResult && [numResult boolValue]) {
            [_rdHostSSL setState:NSControlStateValueOn];
        }
        else {
            [_rdHostSSL setState:NSControlStateValueOff];
        }
    }
    else {
        [_rdHostPort setStringValue:@""];
        [_rdHostSSL setEnabled:NO];

        numResult = [[self preferences] preferenceForKey:@"atlantis.world.ssl" withCharacter:nil fallback:NO];
        if (numResult && [numResult boolValue]) {
            [_rdHostSSL setState:NSControlStateValueOn];
        }
        else {
            [_rdHostSSL setState:NSControlStateValueOff];
        }
        
    }
    
    [[_rdCharacterName cell] setPlaceholderString:[self character]];

    result = [[self preferences] preferenceForKey:@"atlantis.world.character" withCharacter:[self character] fallback:NO];
    if (result && (![self character] || ![result isEqualToString:[self character]]))
        [_rdCharacterName setStringValue:result];
    else
        [_rdCharacterName setStringValue:@""];

    result = [[self preferences] preferenceForKey:@"atlantis.world.password" withCharacter:[self character] fallback:NO];
    if (result)
        [_rdCharacterPass setStringValue:result];    
    else
        [_rdCharacterPass setStringValue:@""];
    
    numResult = [[self preferences] preferenceForKey:@"atlantis.world.codebase" withCharacter:nil fallback:NO];
    NSInteger serverType = [numResult integerValue];
    NSInteger serverTypeCount = [_rdServerType numberOfItems];
    if (serverTypeCount > 0) {
        if (serverType < 0 || serverType >= serverTypeCount)
            serverType = 0;
        [_rdServerType selectItemAtIndex:serverType];
    }

    if ([self character]) {
        [_rdServerType setEnabled:NO];
        [_rdCharacterInternal setStringValue:[self character]];
        [_rdCharacterInternal setEnabled:YES];
        [_rdKeepaliveLogic setEnabled:NO];
    }
    else {
        [_rdServerType setEnabled:YES];
        [_rdCharacterInternal setEnabled:NO];
        [_rdKeepaliveLogic setEnabled:YES];
    }
        
}


@end
