//
//  MCPEditHandler.m
//  Atlantis
//
//  Created by Rachel Blackman on 9/10/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import "MCPEditHandler.h"
#import "MCPLocalEditor.h"
#import "AtlantisState.h"
#import "MCPMessage.h"

@implementation MCPEditHandler

- (float) minVersion:(NSString *)namespace
{
    return 1.0;
}

- (float) maxVersion:(NSString *)namespace
{
    return 1.0;
}

- (void) handleMessage:(MCPMessage *)message withState:(AtlantisState *)state
{
    // The editor stays until its window or world closes.
    [[[MCPLocalEditor alloc] initForMessage:message withWorld:[state world]] release];
}


@end
