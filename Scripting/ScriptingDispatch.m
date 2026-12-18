//
//  ScriptingDispatch.m
//  Atlantis
//
//  Created by Rachel Blackman on 7/13/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import "ScriptingDispatch.h"
#import "ScriptingEngine.h"
#import "RDAtlantisMainController.h"
#import "AtlantisState.h"

@implementation ScriptingDispatch

- (id) init
{
    self = [super init];
    if (self) {
        _rdScriptingEngines = [[NSMutableDictionary alloc] init];
    }
    return self;
}

- (void) dealloc
{
    [_rdScriptingEngines release];
    [super dealloc];
}

- (void) addScriptingEngine:(ScriptingEngine *)engine
{
    if (engine && [engine scriptEngineName])
        [_rdScriptingEngines setObject:engine forKey:[engine scriptEngineName]];
}

- (ScriptingEngine *) engineForLanguage:(NSString *) language
{
    return [_rdScriptingEngines objectForKey:language];
}

- (NSArray *) languages
{
    return [[_rdScriptingEngines allKeys] sortedArrayUsingSelector:@selector(compare:)];
}

- (void) refreshEngines:(AtlantisState *)state
{
    NSEnumerator *engineEnum = [_rdScriptingEngines objectEnumerator];
    
    ScriptingEngine *walk;
    
    while (walk = [engineEnum nextObject]) {
        if ([walk engineNeedsReinit]) 
            [walk engineReinit:state];
    }
}

- (id) executeScript:(NSString *) scriptString withState:(AtlantisState *)state inLanguage:(NSString *)language
{
    ScriptingEngine *engine = [self engineForLanguage:language];
    
    if (!engine)
        return NO;

    CFUUIDRef   uuid;
    CFStringRef string;
 
    uuid = CFUUIDCreate( NULL );
    string = CFUUIDCreateString( NULL, uuid );
        
    [state setExtraData:(NSString *)string forKey:@"event.uuid"];
    [[RDAtlantisMainController controller] addState:state forSession:(NSString *)string];

    id result = [engine executeFunction:scriptString withState:state];

    [[RDAtlantisMainController controller] finishedSession:(NSString *)string];
    
    CFRelease(string);
    CFRelease(uuid);
    
    return result;
}

+ (BOOL) sourceExpandsVariables:(NSString *) source
{
    return [source containsString:@"%{"];
}

+ (NSString *) expansionWarningForSource:(NSString *) source
{
    NSString *excerpt = [[source componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]] componentsJoinedByString:@" "];
    if ([excerpt length] > 60) {
        NSRange cut = [excerpt rangeOfComposedCharacterSequencesForRange:NSMakeRange(0, 60)];
        excerpt = [[excerpt substringWithRange:cut] stringByAppendingString:@"…"];
    }
    return [NSString stringWithFormat:NSLocalizedString(
        @"The script \"%@\" uses %%{...} variables. Atlantis pastes their values into the script's code "
        @"without escaping, so text from the server, such as another player's line, could run as code. "
        @"Read values from AtlantisState instead, for example AtlantisState[\"regexp.1\"]. "
        @"This message is shown once for each script.", nil), excerpt];
}

@end
