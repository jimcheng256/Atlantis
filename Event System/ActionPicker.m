//
//  ActionPicker.m
//  Atlantis
//
//  Created by Rachel Blackman on 3/3/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import "ActionPicker.h"
#import <objc/message.h>

static ActionPicker *s_Picker = nil;

@implementation ActionPicker

+ (ActionPicker *) sharedPanel
{
    if (!s_Picker) {
        s_Picker = [[ActionPicker alloc] init];
    }
    
    return s_Picker;
}

- (NSMenu *) menuForActions:(NSArray *) actions withTarget:(id) obj
{
    NSMenu *myMenu;
    
    myMenu = [NSMenu new];
    
    NSEnumerator *actionEnum = [actions objectEnumerator];
    
    Class classWalk;
    
    NSString* (*SendReturningString)(id, SEL) = (NSString* (*)(id, SEL))objc_msgSend;
    
    while (classWalk = [actionEnum nextObject]) {
        NSString *result = SendReturningString(classWalk,@selector(actionName));
        
        NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:result action:@selector(addAction:) keyEquivalent:@""];
        [item setTarget:obj];
        [item setRepresentedObject:classWalk];
        [myMenu addItem:item];
    }
    
    return myMenu;
}


@end
