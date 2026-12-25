//
//  Condition-Negate.m
//  Atlantis
//
//  Created by Rachel Blackman on 3/18/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import "Condition-Negate.h"
#import "RDAtlantisMainController.h"
#import "RDAtlantisEventItem.h"
#import "ConditionClasses.h"
#import <objc/runtime.h>
#import <objc/message.h>

@interface Condition_Negate (Private)
- (void) resetContentView;
- (void) setChildConditionClass:(NSInteger) index;
@end


@implementation Condition_Negate {
    NSArray *_configurationNibObjects;
}

#pragma Event System Protocol

+ (NSString *) conditionName
{
    // TODO: Localize
    return @"Logic: Negated Condition";
}

+ (NSString *) conditionDescription
{
    // TODO: Localize
    return @"Test to see that another condition is NOT true.";
}

- (id) init
{
    self = [super init];
    if (self) {
        _rdChildCondition = nil;
        [self setChildConditionClass:0];
    }
    return self;
}

- (id) initWithCoder:(NSCoder *) coder
{
    self = [super initWithCoder:coder];
    if (self) {
        [_rdChildCondition release];
        _rdChildCondition = [[coder decodeObjectForKey:@"negatedCondition"] retain];
    }
    return self;
}

- (void) encodeWithCoder:(NSCoder *) coder
{
    [super encodeWithCoder:coder];
    [coder encodeObject:_rdChildCondition forKey:@"negatedCondition"];
}

- (void) dealloc
{
    if (_rdDisplayView) {
        [NSObject cancelPreviousPerformRequestsWithTarget:_rdDisplayView selector:@selector(setHidden:) object:nil];
        [_rdDisplayView removeAllItems];
    }
    [_rdConditionPicker setTarget:nil];
    [_rdConditionPicker setAction:NULL];
    [_configurationNibObjects release];
    [_rdChildCondition release];
    [super dealloc];
}

- (void) resetContentView
{
    RDChainedListItem *item = [[RDAtlantisConditionItem alloc] initWithFrame:NSMakeRect(0,0,300,200)];
    RDChainedListItem *old = [_rdDisplayView itemAtPosition:0];
    [_rdDisplayView setHidden:YES];

    if (old)
        [_rdDisplayView removeItem:old];

    NSArray *conditionClasses = [[[RDAtlantisMainController controller] eventConditions] conditions];
    NSUInteger conditionIndex = [conditionClasses indexOfObject:[_rdChildCondition class]];
    if (conditionIndex < NSNotFound) {
        [_rdConditionPicker selectItemAtIndex:(NSInteger)conditionIndex];
    }
    
    [item setTitle:[_rdChildCondition conditionName]];
    [item setMainContentView:[_rdChildCondition conditionConfigurationView]];
    [item setAlternateContentView:[_rdChildCondition conditionConfigurationView]];
    // #110: Lemuria animates these changes. Make them before adding the item,
    // or the item that contains this view starts a second animation, which throws.
    [item setShowsAlternate:YES];
    [item setShowsAlternate:NO];
    [item resynch];
    [_rdDisplayView addItem:item];
    [_rdDisplayView performSelector:@selector(setHidden:) withObject:(id)NO afterDelay:0.1];
    [item release];
}

- (void) setChildConditionClass:(NSInteger) index
{
    BaseCondition *newCondition = nil;
    
    NSArray *conditionClasses = [[[RDAtlantisMainController controller] eventConditions] conditions];
    if ((index < 0) || ((NSUInteger)index >= [conditionClasses count]))
        return;
        
    Class newClass = [conditionClasses objectAtIndex:(NSUInteger)index];
    if (newClass && ![_rdChildCondition isKindOfClass:newClass]) {    
        newCondition = [[newClass alloc] init];
    }
    
    if (newCondition) {
        BaseCondition *oldCondition = _rdChildCondition;
        _rdChildCondition = newCondition;

        if (_rdInternalConfigurationView) {
            [self resetContentView];
        }
        
        [oldCondition release];
    }
}

#pragma mark Execution

- (BOOL) isTrueForState:(AtlantisState *) state
{
    // Negate!
    return ![_rdChildCondition isTrueForState:state];
}

#pragma mark Configuration

- (void) conditionTypeChanged:(id) sender
{
    NSInteger selected = [_rdConditionPicker indexOfSelectedItem];
    
    [self setChildConditionClass:selected];
}

- (NSView *) conditionConfigurationView
{
    if (!_rdInternalConfigurationView) {
        NSArray *objects = nil;
        if (![[NSBundle mainBundle] loadNibNamed:@"CondConf_Negate" owner:self topLevelObjects:&objects])
            return nil;
        _configurationNibObjects = [objects retain];
        [_rdConditionPicker removeAllItems];
        NSArray *conditionClasses = [[[RDAtlantisMainController controller] eventConditions] conditions];
        NSEnumerator *classEnum = [conditionClasses objectEnumerator];
        Class classWalk;
        
        NSString* (*SendReturningString)(id, SEL) = (NSString* (*)(id, SEL))objc_msgSend;
        
        while (classWalk = [classEnum nextObject]) {
            NSString *result = SendReturningString(classWalk,@selector(conditionName));
            [_rdConditionPicker addItemWithTitle:result];
        }

        [_rdDisplayView setAutocollapse:YES];

        [self resetContentView];
        
        [_rdInternalConfigurationView setNeedsDisplay:YES];
    }
    
    return _rdInternalConfigurationView;
}

@end
