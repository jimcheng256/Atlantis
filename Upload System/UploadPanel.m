#import "../Core/AtlantisProfile.h"
//
//  UploadPanel.m
//  Atlantis
//
//  Created by Rachel Blackman on 7/28/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import "UploadPanel.h"
#import "AtlantisState.h"
#import "CodeUploader.h"
#import "TextfileUploader.h"
#import "RDAtlantisWorldInstance.h"

@implementation UploadPanel

- (id) initWithState:(AtlantisState *)state
{
    self = [super init];
    if (self) {
        _rdState = [state retain];
        _rdPanel = nil;
    }
    return self;
}

- (void) dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_rdOptionsView release];
    [_rdState release];
    [super dealloc];
}

- (void) codeToggled:(id) sender
{
    BOOL enabled = YES;
    
    if ([_rdCodeButton state] == NSControlStateValueOn) {
        enabled = NO;
    }
    
    [_rdDelayField setEnabled:enabled];
    [_rdPrefixField setEnabled:enabled];
    [_rdSuffixField setEnabled:enabled];
}

- (void)completePanel:(NSOpenPanel *)sheet response:(NSModalResponse)returnCode
{
    [[NSNotificationCenter defaultCenter] removeObserver:self name:NSWindowWillCloseNotification object:nil];
    [sheet setDelegate:nil];
    [sheet setAccessoryView:nil];
    _rdPanel = nil;
    if (returnCode == NSModalResponseOK) {
        NSString *filename = [[sheet URL] path];
        if (!filename) {
            return;
        }
        [RDAtlantisDefaults() setObject:[[sheet directoryURL] path] forKey:@"atlantis.upload.directory"];
        if ([_rdCodeButton state] == NSControlStateValueOn) {
            CodeUploader *uploader = [[CodeUploader alloc] initWithFile:filename forWorld:[_rdState world] atInterval:1 withPrefix:nil suffix:nil];

            if (uploader)    
                [[_rdState world] outputStatus:[NSString stringWithFormat:@"Uploading '%@'", filename] toSpawn:[_rdState spawnPath]];
            else
                [[_rdState world] outputStatus:@"Error in upload engine!" toSpawn:[_rdState spawnPath]];
            [uploader release];
        }
        else {
            unsigned int delay = [_rdDelayField intValue];
            NSString *prefix = [_rdPrefixField stringValue];
            NSString *suffix = [_rdSuffixField stringValue];
            
            TextfileUploader *uploader = [[TextfileUploader alloc] initWithFile:filename forWorld:[_rdState world] atInterval:delay withPrefix:prefix suffix:suffix];

            if (uploader)    
                [[_rdState world] outputStatus:[NSString stringWithFormat:@"Uploading '%@'", filename] toSpawn:[_rdState spawnPath]];
            else
                [[_rdState world] outputStatus:@"Error in upload engine!" toSpawn:[_rdState spawnPath]];
            [uploader release];
        }
    }
}

- (void)parentWindowWillClose:(NSNotification *)notification
{
    [_rdPanel cancel:nil];
}

- (BOOL) openPanel
{
    return [self openPanelForWindow:[NSApp keyWindow]];
}

- (BOOL) openPanelForWindow:(NSWindow *)window
{
    if (!_rdState)
        return NO;
    
    if (![_rdState world])
        return NO;
        
    if (![[_rdState world] isConnected])
        return NO;
        
    if (_rdPanel || !window)
        return NO;

    if (!_rdOptionsView) {
        if (![[NSBundle mainBundle] loadNibNamed:@"UploadPanel" owner:self topLevelObjects:NULL] || !_rdOptionsView)
            return NO;
        [_rdOptionsView retain];
    }
    [_rdPrefixField setStringValue:@""];
    [_rdSuffixField setStringValue:@""];
    [_rdDelayField setStringValue:@"1"];
    [_rdCodeButton setState:NSControlStateValueOff];

    _rdPanel = [NSOpenPanel openPanel];
    [_rdPanel setAccessoryView:_rdOptionsView];
    [_rdPanel setDelegate:self];

    NSString *lastDirectory = [RDAtlantisDefaults() objectForKey:@"atlantis.upload.directory"];
    if (!lastDirectory)
        lastDirectory = @"~/Documents";

    NSOpenPanel *panel = _rdPanel;
    [panel setDirectoryURL:[NSURL fileURLWithPath:[lastDirectory stringByExpandingTildeInPath] isDirectory:YES]];
    [panel setNameFieldStringValue:@""];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(parentWindowWillClose:)
                                                 name:NSWindowWillCloseNotification object:window];
    [panel beginSheetModalForWindow:window completionHandler:^(NSModalResponse response) {
        [self completePanel:panel response:response];
    }];
    return YES;
}

@end
