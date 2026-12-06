//
//  ActionPicker.h
//  Atlantis
//
//  Created by Rachel Blackman on 3/3/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import <Cocoa/Cocoa.h>


@interface ActionPicker : NSWindowController

+ (ActionPicker *) sharedPanel;
- (NSMenu *) menuForActions:(NSArray *) choices withTarget:(id) obj;

@end
