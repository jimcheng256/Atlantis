//
//  BaseAction.h
//  Atlantis
//
//  Created by Rachel Blackman on 3/1/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import <Cocoa/Cocoa.h>
#import "EventActionProtocol.h"

@class AtlantisState;

typedef enum {
    AtlantisTypeUI,
    AtlantisTypeEvent,
    AtlantisTypeAlias
} AtlantisEventType;

@interface BaseAction : NSObject <EventActionProtocol,NSCoding> {

    BOOL _rdWarnedAboutConfiguration;
}

+ (NSNumber *) validForType:(AtlantisEventType) type;

- (BOOL) executeForState:(AtlantisState *) state;

// Reports a setting that keeps this action from running, as a status line in
// the event's spawn and in the system log. Only the first call has an effect,
// so an action that runs on every line doesn't repeat it.
- (void) warnAboutConfiguration:(NSString *) message forState:(AtlantisState *) state;

@end
