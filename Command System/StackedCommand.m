//
//  StackedCommand.m
//  Atlantis
//
//  Created by Rachel Blackman on 4/5/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import "StackedCommand.h"
#import "AtlantisState.h"
#import "RDAtlantisWorldInstance.h"
#include <limits.h>

static int AppendStackedCommandDigit(int repeats, int digit)
{
    if (repeats > (INT_MAX - digit) / 10)
        return INT_MAX;
    return repeats * 10 + digit;
}

// The most lines one /sc can send (#18). They are all sent at once, so a
// mistyped count could otherwise hang Atlantis or flood the server.
static const NSUInteger RDStackedCommandLimit = 100;

@implementation StackedCommand

// The lines a stack sends, in order, or nil when there are too many.
- (NSArray *) linesForStack:(NSString *) stack
{
    NSMutableArray *lines = [NSMutableArray array];
    NSCharacterSet *digitSet = [NSCharacterSet characterSetWithCharactersInString:@"1234567890"];
    NSUInteger length = [stack length];
    NSUInteger position = 0;

    while (position < length) {
        int repeats = 0;
        while (position < length && [digitSet characterIsMember:[stack characterAtIndex:position]]) {
            repeats = AppendStackedCommandDigit(repeats, [stack characterAtIndex:position] - '0');
            position++;
        }

        NSUInteger start = position;
        while (position < length && ![digitSet characterIsMember:[stack characterAtIndex:position]])
            position++;
        if (position == start)
            break;

        if ((NSUInteger)repeats > RDStackedCommandLimit - [lines count])
            return nil;
        NSString *command = [stack substringWithRange:NSMakeRange(start, position - start)];
        for (int loop = 0; loop < repeats; loop++)
            [lines addObject:command];
    }

    return lines;
}

- (NSString *) checkOptionsForState:(AtlantisState *) state
{
    NSDictionary *commandParams = [state extraDataForKey:@"RDCommandParams"];
    
    NSString *target = [commandParams objectForKey:@"RDOptsMainData"];
    
    if (!target) {
        return @"StackedCommand expects a parameter!";
    }
    else if ([commandParams count] > 2) {
        return @"StackedCommand expects only one parameter!";
    }
    else if (![self linesForStack:target]) {
        // TODO: Localize
        return [NSString stringWithFormat:@"It would send more than %lu lines. Nothing was sent.",
                                          (unsigned long)RDStackedCommandLimit];
    }
    
    return nil;
}

- (void) executeForState:(AtlantisState *) state
{
    NSDictionary *commandParams = [state extraDataForKey:@"RDCommandParams"];    
    NSString *stack = [commandParams objectForKey:@"RDOptsMainData"];

    [[state world] outputStatus:[NSString stringWithFormat:@"Executing stacked command: %@", stack] toSpawn:[state spawnPath]];

    for (NSString *line in [self linesForStack:stack])
        [[state world] sendString:line];
}

@end
