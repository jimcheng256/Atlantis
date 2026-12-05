//
//  WorldInfoEditor.m
//  Atlantis
//
//  Created by Rachel Blackman on 9/9/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import "WorldInfoEditor.h"


@implementation WorldInfoEditor


- (id) initWithWorld:(RDAtlantisWorldPreferences *)prefs forCharacter:(NSString *) character
{
    self = [super initWithWorld:prefs forCharacter:character];
    if (self) {
        [self loadConfigurationNibNamed:@"WorldConf_Info"];
        [_rdWebsite setDelegate:self];
        [_rdDescription setDelegate:self];
        
        [self worldWasUpdated:nil];
    }
    return self;
}

- (void) dealloc
{
    [_rdWebsite setDelegate:nil];
    [_rdDescription setDelegate:nil];
    [_rdIconOverride setTarget:nil];
    [_rdIconOverride setAction:NULL];
    [super dealloc];
}

- (NSString *) configTabName
{
    return @"Info";
}

- (NSView *) configTabView
{
    return _rdConfigView;
}

- (void) finalCommit
{
    // Read every field before saving any. A save can post a world update
    // that reloads these controls, and the text storage string is live.
    NSString *websiteString = [[[_rdWebsite stringValue] copy] autorelease];
    NSString *descriptionString = [[[[_rdDescription textStorage] string] copy] autorelease];
    NSImage *worldIcon = [[[_rdIconWell image] retain] autorelease];

    if (![self character]) {
        if (websiteString && [websiteString length]) {
            [[self preferences] setPreference:websiteString forKey:@"atlantis.world.website" withCharacter:[self character]];
        }
        else {
            [[self preferences] removePreferenceForKey:@"atlantis.world.website" withCharacter:[self character]];
        }

        if (descriptionString && [descriptionString length]) {
            [[self preferences] setPreference:descriptionString forKey:@"atlantis.world.description" withCharacter:[self character]];
        }
        else {
            [[self preferences] removePreferenceForKey:@"atlantis.world.description" withCharacter:[self character]];
        }
        
    }

    if (![self character] || ([_rdIconOverride state] == NSControlStateValueOn)) {
        if (worldIcon) {
            [[self preferences] setPreference:worldIcon forKey:@"atlantis.info.icon" withCharacter:[self character]];
        }
        else {
            [[self preferences] removePreferenceForKey:@"atlantis.info.icon" withCharacter:[self character]];
        }
    }
}

- (void) iconOverrideToggle:(id) sender
{
    BOOL edit = [sender state] == NSControlStateValueOn;
    
    [_rdIconWell setEditable:edit];
    if (!edit) {
        [[self preferences] removePreferenceForKey:@"atlantis.info.icon" withCharacter:[self character]];
        NSImage *l_image = [[self preferences] preferenceForKey:@"atlantis.info.icon" withCharacter:nil];
        [_rdIconWell setImage:l_image];
    }
    
    [[self preferences] setPreference:[NSNumber numberWithBool:edit] forKey:@"atlantis.info.iconOverride" withCharacter:[self character]];
}

- (void) worldWasUpdated:(NSNotification *)notification
{
    NSString *result = [[self preferences] preferenceForKey:@"atlantis.world.website" withCharacter:[self character]];
    if (result) {
        [_rdWebsite setStringValue:result];
    }
    else {
        [_rdWebsite setStringValue:@""];
    }
    
    result = [[self preferences] preferenceForKey:@"atlantis.world.description" withCharacter:[self character]];
    NSMutableString *mutString = [[_rdDescription textStorage] mutableString];
    if (result) {
        [mutString setString:result];
    }
    else {
        [mutString setString:@""];
    }    
    
    NSImage *icon = [[self preferences] preferenceForKey:@"atlantis.info.icon" withCharacter:[self character]];
    if (icon) {
        [_rdIconWell setImage:icon];
    }
    else {
        [_rdIconWell setImage:nil];
    }
    
    BOOL editIcon = [[[self preferences] preferenceForKey:@"atlantis.info.iconOverride" withCharacter:[self character]] boolValue];
    [_rdIconOverride setState:editIcon ? NSControlStateValueOn : NSControlStateValueOff];
    if (!editIcon && ![self character])
        editIcon = YES;
    
    [_rdWebsite setEditable:(![self character])];
    [_rdDescription setEditable:(![self character])];
    [_rdIconWell setEditable:editIcon];
    
    [_rdIconOverride setHidden:![self character]];
    [_rdIconOverride setTarget:self];
    [_rdIconOverride setAction:@selector(iconOverrideToggle:)];
}

- (void) launchWebsite:(id) sender
{
    NSString *urlString = [_rdWebsite stringValue];
    if (urlString) {
        NSURL *url = [NSURL URLWithString:urlString];
        [[NSWorkspace sharedWorkspace] openURL:url];
    }
}


@end
