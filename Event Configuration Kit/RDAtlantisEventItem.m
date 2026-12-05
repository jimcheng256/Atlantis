//
//  RDAtlantisEventItem.m
//  Atlantis
//
//  Created by Rachel Blackman on 5/19/07.
//  Copyright 2007 Riverdark Studios. All rights reserved.
//

#import "RDAtlantisEventItem.h"


@implementation RDAtlantisConditionItem

- (void) viewDidMoveToSuperview
{
    [super viewDidMoveToSuperview];
    if (![self superview]) {
        // The condition owns its reusable view after the row is discarded.
        [self setMainContentView:nil];
        [self setAlternateContentView:nil];
        _rdCondition = nil;
    }
}

- (id <EventConditionProtocol>) itemCondition
{
    return _rdCondition;
}

- (void) setItemCondition:(id <EventConditionProtocol>)condition
{
    _rdCondition = condition;
}


@end

@implementation RDAtlantisActionItem

- (void) viewDidMoveToSuperview
{
    [super viewDidMoveToSuperview];
    if (![self superview]) {
        // The action owns its reusable view after the row is discarded.
        [self setMainContentView:nil];
        [self setAlternateContentView:nil];
        _rdAction = nil;
    }
}


- (id <EventActionProtocol>) itemAction
{
    return _rdAction;
}

- (void) setItemAction:(id <EventActionProtocol>)action
{
    _rdAction = action;
}

@end


