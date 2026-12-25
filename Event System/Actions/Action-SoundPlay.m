#import "../../Core/AtlantisProfile.h"
//
//  Action-SoundPlay.m
//  Atlantis
//
//  Created by Rachel Blackman on 4/9/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import "Action-SoundPlay.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>


@implementation Action_SoundPlay


+ (NSString *) actionName
{
    // TODO: Localize
    return @"Sound: Play Sound";
}

+ (NSString *) actionDescription
{
    // TODO: Localize
    return @"Play a WAV, AIFF, SND, MP3, AAC, M4A, FLAC or CAF file.";
}

+ (NSNumber *) validForType:(AtlantisEventType) type
{
    if ((type == AtlantisTypeUI) || (type == AtlantisTypeEvent))
        return [NSNumber numberWithBool:YES];
        
    return [NSNumber numberWithBool:NO];
}

- (id) init
{
    self = [super init];
    if (self) {
        _rdSound = nil;
        _rdSoundFilename = nil;
        _rdPanelIsOpen = NO;
    }
    return self;
}

- (void) dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_rdBrowseButton setTarget:nil];
    [_rdInternalConfigurationView release];
    [_rdSound release];
    [_rdSoundFilename release];
    [super dealloc];
}

- (id) initWithCoder:(NSCoder *) coder
{
    self = [super initWithCoder:coder];
    if (self) {
        _rdSoundFilename = [[coder decodeObjectForKey:@"action.sound"] retain];
        
        if (_rdSoundFilename) {
            NSURL *fileURL = [NSURL fileURLWithPath:_rdSoundFilename];
            _rdSound = [[AVAudioPlayer alloc] initWithContentsOfURL:fileURL error:nil];
        }
    }
    return self;
}

- (void) encodeWithCoder:(NSCoder *)coder
{
    [super encodeWithCoder:coder];
    if (_rdSoundFilename)
        [coder encodeObject:_rdSoundFilename forKey:@"action.sound"];
}

- (BOOL) executeForState:(AtlantisState *) state
{
    if (!_rdSound && _rdSoundFilename) {
        NSURL *fileURL = [NSURL fileURLWithPath:_rdSoundFilename];
        _rdSound = [[AVAudioPlayer alloc] initWithContentsOfURL:fileURL error:nil];
    }

    if (_rdSound && !_rdSound.playing) {
        [_rdSound play];
    }

    return NO;
}

- (NSView *) actionConfigurationView
{
    if (!_rdInternalConfigurationView
        && [[NSBundle mainBundle] loadNibNamed:@"ActionConf_PlaySound" owner:self topLevelObjects:NULL]) {
        [_rdInternalConfigurationView retain];
    }

    if (_rdSoundFilename)
        [_rdSoundFilenameField setStringValue:_rdSoundFilename];
        
    return _rdInternalConfigurationView;
}

- (void)completeSoundPanel:(NSOpenPanel *)panel response:(NSModalResponse)returnCode
{
    if (returnCode == NSModalResponseOK) {
        [RDAtlantisDefaults() setObject:[[panel directoryURL] path] forKey:@"action.sound.lastDirectory"];
        
        [_rdSoundFilename release];
        _rdSoundFilename = [[[panel URL] path] retain];
        [_rdSound release];
        NSURL *fileURL = [NSURL fileURLWithPath:_rdSoundFilename];
        _rdSound = [[AVAudioPlayer alloc] initWithContentsOfURL:fileURL error:nil];
        [_rdSoundFilenameField setStringValue:_rdSoundFilename];
    }    
    
    [[NSNotificationCenter defaultCenter] removeObserver:self name:NSWindowWillCloseNotification object:nil];
    _rdOpenPanel = nil;
    _rdPanelIsOpen = NO;
}

- (void) soundEditorWindowWillClose:(NSNotification *)notification
{
    [_rdOpenPanel cancel:nil];
}

- (void) browseForFile:(id) sender
{
    NSWindow *window = [_rdInternalConfigurationView window];
    if (_rdPanelIsOpen || !window)
        return;
        
    NSString *lastPath = [RDAtlantisDefaults() stringForKey:@"action.sound.lastDirectory"];
        
    if (!lastPath)
        lastPath = @"~/Documents";
        
    lastPath = [lastPath stringByExpandingTildeInPath];
        
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    [panel setDirectoryURL:[NSURL fileURLWithPath:lastPath isDirectory:YES]];
    NSArray *extensions = @[@"wav", @"aif", @"aiff", @"snd", @"mp3", @"aac",
                            @"m4a", @"flac", @"caf"];
    NSMutableArray<UTType *> *types = [NSMutableArray arrayWithCapacity:[extensions count]];
    for (NSString *extension in extensions) {
        [types addObject:[UTType typeWithFilenameExtension:extension]];
    }
    [panel setAllowedContentTypes:types];
    _rdOpenPanel = panel;
    _rdPanelIsOpen = YES;
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(soundEditorWindowWillClose:)
                                                 name:NSWindowWillCloseNotification object:window];
    [panel beginSheetModalForWindow:window completionHandler:^(NSModalResponse response) {
        [self completeSoundPanel:panel response:response];
    }];
}

@end
