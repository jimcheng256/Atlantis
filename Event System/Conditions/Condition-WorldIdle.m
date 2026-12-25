//
//  Condition-WorldIdle.m
//  Atlantis
//
//  Created by Rachel Blackman on 4/10/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import "Condition-WorldIdle.h"
#import "AtlantisState.h"
#import "RDAtlantisWorldInstance.h"

@implementation Condition_WorldIdle {
    NSArray *_configurationNibObjects;
}

+ (NSString *) conditionName
{
    // TODO: Localize
    return @"World: User Idle for at least ...";
}

+ (NSString *) conditionDescription
{
    // TODO: Localize
    return @"Execute this event when the user (you) has not sent anything to the world for X seconds.";
}

- (id) init
{
    self = [super init];
    if (self) {
        _rdInterval = 600;
    }
    return self;
}

- (id) initWithCoder:(NSCoder *) coder
{
    self = [super initWithCoder:coder];
    if (self) {
        _rdInterval = [coder decodeDoubleForKey:@"idle.interval"];
    }
    return self;
}

- (void) encodeWithCoder:(NSCoder *) coder
{
    [super encodeWithCoder:coder];
    [coder encodeDouble:_rdInterval forKey:@"idle.interval"];
}

#pragma mark Execution

- (BOOL) isTrueForState:(AtlantisState *) state
{
    if (![state world])
        return NO;
        
    // #96: the last activity is from before this connection until the
    // connection is recorded.
    if (![[state world] isConnected] || ![[state world] connectedSince])
        return NO;
        
    NSDate *lastNetActivity = [[state world] lastNetActivity];

    if ([[NSDate date] timeIntervalSinceDate:lastNetActivity] >= _rdInterval)
        return YES;
    
    return NO;
}

#pragma mark Configuration

- (void) dealloc
{
    [_rdActualText setDelegate:nil];
    [_configurationNibObjects release];
    [super dealloc];
}

// An empty field also counts as 0.
- (void) updateZeroIntervalNote
{
    [_rdZeroIntervalNote setHidden:[_rdActualText doubleValue] > 0];
}

- (void) controlTextDidChange:(NSNotification *) notification
{
    [self updateZeroIntervalNote];
}

- (void) controlTextDidEndEditing:(NSNotification *) notification
{
    _rdInterval = [_rdActualText doubleValue];
    [self updateZeroIntervalNote];
}


- (NSView *) conditionConfigurationView
{
    if (!_rdInternalConfigurationView) {
        NSArray *objects = nil;
        if (![[NSBundle mainBundle] loadNibNamed:@"CondConf_WorldIdle" owner:self topLevelObjects:&objects])
            return nil;
        _configurationNibObjects = [objects retain];
    }

    [_rdActualText setDelegate:self];
    [_rdActualText setDoubleValue:_rdInterval];
    [self updateZeroIntervalNote];
    
    return _rdInternalConfigurationView;
}


@end
