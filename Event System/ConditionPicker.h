//
//  ConditionPicker.h
//  Atlantis
//
//  Created by Rachel Blackman on 3/6/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import <Cocoa/Cocoa.h>


@interface ConditionPicker : NSWindowController

+ (ConditionPicker *) sharedPanel;
- (NSMenu *) menuForConditions:(NSArray *) choices withTarget:(id) obj;

@end
