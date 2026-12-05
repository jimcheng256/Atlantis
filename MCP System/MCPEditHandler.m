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
    // The creation reference keeps the editor open after this returns, and is
    // never released. Ownership and world closure are reviewed separately; see
    // "MCP Local Editor remains open when its world closes" in DiscoveredBugs.md.
    (void)[[MCPLocalEditor alloc] initForMessage:message withWorld:[state world]];
}


@end
