//
//  ToolbarWorldStatusController.m
//  Atlantis
//
//  Created by Rachel Blackman on 9/9/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import "ToolbarWorldStatusController.h"
#import "AtlantisState.h"
#import "RDAtlantisWorldInstance.h"
#import "RDAtlantisSpawn.h"
#import <Lemuria/Lemuria.h>

@implementation ToolbarWorldStatusController


- (id) init
{
    self = [super init];
    if (self) {
        if ([NSBundle loadNibNamed:@"ToolbarStatus" owner:self]) {
        
        }    
    }
    return self;
}

- (void) dealloc
{
    [_rdSSLButton setTarget:nil];
    [_rdMCCPButton setTarget:nil];
    [_rdMCPButton setTarget:nil];
    // The legacy nib loader transfers ownership of the top-level view.
    [_rdStatusView release];
    [super dealloc];
}

- (NSView *) contentView
{
    return _rdStatusView;
}

- (void) buttonPushed:(id) sender
{
    RDAtlantisWorldInstance *world = nil;
    RDAtlantisSpawn *spawn = nil;
    
    id <RDNestedViewDescriptor> curView = [[RDNestedViewManager manager] currentFocusedView];

    if (curView && [(NSObject *)curView isKindOfClass:[RDAtlantisSpawn class]]) {
        spawn = (RDAtlantisSpawn *)curView;
    }
    
    if (spawn) {
        world = [spawn world];
    }

    if (sender == _rdSSLButton) {
        if (world) {
            if ([world isSSL]) {
                [sender setState:NSControlStateValueOn];
            }
            else {
                [sender setState:NSControlStateValueOff];
            }
        }
        else
            [sender setState:NSControlStateValueOff];
    }

    if (sender == _rdMCCPButton) {
        if (world) {
            if ([world isCompressing]) {
                [sender setState:NSControlStateValueOn];
            }
            else {
                [sender setState:NSControlStateValueOff];
            }
        }
        else
            [sender setState:NSControlStateValueOff];
    }

    if (sender == _rdMCPButton) {
        if (world) {
            if ([world supportsMCP]) {
                [sender setState:NSControlStateValueOn];
            }
            else {
                [sender setState:NSControlStateValueOff];
            }
        }
        else
            [sender setState:NSControlStateValueOff];
    }
}

- (void) updateButton:(id) button forValue:(BOOL) value
{
    if (([button state] == NSControlStateValueOn) != value) {
        [button setState:(value ? NSControlStateValueOn : NSControlStateValueOff)];
    }
}

- (void) updateForWorld:(RDAtlantisWorldInstance *)world
{
    if (world && [world isConnected]) {
        if ([NSApp isActive]) {
            [self updateButton:_rdSSLButton forValue:[world isSSL]];
            [self updateButton:_rdMCCPButton forValue:[world isCompressing]];
            [self updateButton:_rdMCPButton forValue:[world supportsMCP]]; 
        }

        NSDate *now = [NSDate date];
        NSDate *then = [world connectedSince];
        
        NSString *connectString = @"";
        
        if (then) {
            NSTimeInterval connectedFor = [now timeIntervalSinceDate:then];
            unsigned int total = connectedFor;
            unsigned char secs = total % 60;
            total = total / 60;
            unsigned char mins = total % 60;
            total = total / 60;
        
            connectString = [NSString stringWithFormat:@"%02d:%02d:%02d", total, mins, secs];
        }
        else {
            connectString = @"00:00:00";
        }
        
        [_rdConnectedString setStringValue:connectString];         
    }
    else {
        [_rdSSLButton setState:NSControlStateValueOff];
        [_rdMCCPButton setState:NSControlStateValueOff];
        [_rdMCPButton setState:NSControlStateValueOff];
        [_rdConnectedString setStringValue:@"offline"];
    }
}

- (void) updateForState:(AtlantisState *)state
{
    [self updateForWorld:[state world]];
}

@end
