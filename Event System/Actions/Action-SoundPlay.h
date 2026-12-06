//
//  Action-SoundPlay.h
//  Atlantis
//
//  Created by Rachel Blackman on 4/9/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import <Cocoa/Cocoa.h>
#import "BaseAction.h"
#import <AVFoundation/AVFoundation.h>

@interface Action_SoundPlay : BaseAction {

    AVAudioPlayer               *_rdSound;
    NSString                    *_rdSoundFilename;
    
    IBOutlet NSView             *_rdInternalConfigurationView;
    IBOutlet NSTextField        *_rdSoundFilenameField;
    IBOutlet NSButton           *_rdBrowseButton;

    BOOL                         _rdPanelIsOpen;
    NSOpenPanel                 *_rdOpenPanel;

}

- (IBAction) browseForFile:(id) sender;

@end
