//
//  Action-TextSpeak.m
//  Atlantis
//
//  Created by Rachel Blackman on 7/29/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import "Action-TextSpeak.h"
#import "NSStringExtensions.h"
#import "AtlantisState.h"


@implementation Action_TextSpeak {
    NSArray *_configurationNibObjects;
}


- (id) init
{
    self = [super init];
    if (self) {
        _rdString = nil;        
        _rdSpeaker = [[AVSpeechSynthesizer alloc] init];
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
    [_rdActualText setDelegate:nil];
    [_configurationNibObjects release];
    [_rdSpeaker stopSpeakingAtBoundary:AVSpeechBoundaryImmediate];
    [_rdSpeaker release];
    [_rdString release];
    [super dealloc];
}

- (id) initWithCoder:(NSCoder *) coder
{
    self = [super initWithCoder:coder];
    if (self) {
        _rdString = [[coder decodeObjectForKey:@"action.speechString"] retain];
        _rdSpeaker = [[AVSpeechSynthesizer alloc] init];
    }
    return self;
}

- (void) encodeWithCoder:(NSCoder *) coder;
{
    [super encodeWithCoder:coder];
    [coder encodeObject:_rdString forKey:@"action.speechString"];
}


#pragma mark Action Implementation

+ (NSString *) actionName
{
    // TODO: Localize
    return @"Speech: Speak a given string";
}

+ (NSString *) actionDescription
{
    // TODO: Localize
    return @"Speak a specific string aloud";
}

- (NSString *) actionDescription
{
    // TODO: Localize
    NSString *result = [NSString stringWithFormat:@"Speak '%@' aloud.",
                        _rdString ? _rdString : @""];
                        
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
    NSString *newString = [_rdString expandWithDataIn:[state data]];

    if (!newString)
        return NO;

    // The synthesizer stays alive while it speaks. Stop the previous
    // request, then speak with the user's Spoken Content voice and rate.
    [_rdSpeaker stopSpeakingAtBoundary:AVSpeechBoundaryImmediate];
    AVSpeechUtterance *utterance = [AVSpeechUtterance speechUtteranceWithString:newString];
    utterance.prefersAssistiveTechnologySettings = YES;
    [_rdSpeaker speakUtterance:utterance];

    return NO;
}

#pragma mark Configuration Glue

- (NSView *) actionConfigurationView
{
    if (!_rdInternalConfigurationView) {
        NSArray *objects = nil;
        if (![[NSBundle mainBundle] loadNibNamed:@"ActionConf_TextSpeak" owner:self topLevelObjects:&objects])
            return nil;
        _configurationNibObjects = [objects retain];
    }
    
    [_rdActualText setDelegate:self];
    
    if (_rdString)
        [_rdActualText setStringValue:_rdString];
    else
        [_rdActualText setStringValue:@""];
    
    return _rdInternalConfigurationView;
}

- (void) controlTextDidEndEditing:(NSNotification *) notification
{
    [_rdString release];
    _rdString = [[_rdActualText stringValue] retain];
}



@end
