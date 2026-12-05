//
//  ConditionPicker.m
//  Atlantis
//
//  Created by Rachel Blackman on 3/6/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import "ConditionPicker.h"
#import <objc/message.h>

static ConditionPicker *s_cPicker = nil;

@implementation ConditionPicker

+ (ConditionPicker *) sharedPanel
{
    if (!s_cPicker) {
        s_cPicker = [[ConditionPicker alloc] init];
    }
    
    return s_cPicker;
}

- (NSMenu *) menuForConditions:(NSArray *) conditions withTarget:(id) obj
{
    NSMenu *myMenu;
    
    myMenu = [NSMenu new];
    
    NSEnumerator *conditionEnum = [conditions objectEnumerator];
    
    Class classWalk;

    NSString* (*SendReturningString)(id, SEL) = (NSString* (*)(id, SEL))objc_msgSend;
    
    while (classWalk = [conditionEnum nextObject]) {
        NSString *result = SendReturningString(classWalk,@selector(conditionName));
        
        NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:result action:@selector(addCondition:) keyEquivalent:@""];
        [item setTarget:obj];
        [item setRepresentedObject:classWalk];
        [myMenu addItem:item];
    }
    
    return myMenu;
}

@end
