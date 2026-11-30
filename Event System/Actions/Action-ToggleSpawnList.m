//
//  Action-ToggleSpawnList.m
//  Atlantis
//
//  Created by Rachel Blackman on 3/17/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import "Action-ToggleSpawnList.h"
#import "RDAtlantisMainController.h"

@implementation Action_ToggleSpawnList


+ (NSString *) actionName
{
    // TODO: Localize
    return @"Window: Show/Hide Spawn List";
}

+ (NSString *) actionDescription
{
    // TODO: Localize
    return @"Show or hide the spawn list in the current window.";
}

+ (NSNumber *) validForType:(AtlantisEventType) type
{
    if ((type == AtlantisTypeUI) || (type == AtlantisTypeAlias))
        return [NSNumber numberWithBool:YES];
        
    return [NSNumber numberWithBool:NO];
}

- (BOOL) executeForState:(AtlantisState *) state
{
    if (![[RDAtlantisMainController controller] toggleSpawnListInWindow:[NSApp keyWindow]])
        NSBeep();

    return NO;
}



@end
