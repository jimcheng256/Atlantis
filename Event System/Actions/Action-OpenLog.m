//
//  Action-OpenLog.m
//  Atlantis
//
//  Created by Rachel Blackman on 3/18/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import "Action-OpenLog.h"
#import "AtlantisState.h"
#import "RDAtlantisMainController.h"
#import "RDLogType.h"
#import "NSStringExtensions.h"
#import "RDAtlantisSpawn.h"
#import <objc/runtime.h>
#import <objc/message.h>

@implementation Action_OpenLog {
    NSArray *_configurationNibObjects;
}

+ (NSString *) actionName
{
    // TODO: Localize
    return @"Log: Open Specific Logfile";
}

+ (NSString *) actionDescription
{
    // TODO: Localize
    return @"Open a specific predefined logfile and append.";
}

+ (NSNumber *) validForType:(AtlantisEventType) type
{
    if ((type == AtlantisTypeUI) || (type == AtlantisTypeEvent) || (type == AtlantisTypeAlias))
        return [NSNumber numberWithBool:YES];
        
    return [NSNumber numberWithBool:NO];
}

- (id) init
{
    self = [super init];
    if (self) {
        _rdPath = nil;
        _rdLogType = [[NSString alloc] initWithString:@"Text"];
        _rdSpawnPath = nil;
        _rdScrollback = NO;
        _rdTimestamps = NO;
    }
    return self;
}

- (id) initWithCoder:(NSCoder *)coder
{
    self = [super initWithCoder:coder];
    if (self) {
        _rdSpawnPath = [[coder decodeObjectForKey:@"logopen.spawnpath"] retain];
        _rdPath = [[coder decodeObjectForKey:@"logopen.filename"] retain];
        _rdLogType = [[coder decodeObjectForKey:@"logopen.logtype"] retain];
        if (!_rdLogType) {
            _rdLogType = [[NSString alloc] initWithString:@"Text"];
        }
        _rdScrollback = [coder decodeBoolForKey:@"logopen.scrollback"];
        _rdTimestamps = [coder decodeBoolForKey:@"logopen.timestamps"];
    }
    return self;
}

- (void) encodeWithCoder:(NSCoder *) coder
{
    [super encodeWithCoder:coder];
    if (_rdSpawnPath && [_rdSpawnPath length])
        [coder encodeObject:_rdSpawnPath forKey:@"logopen.spawnpath"];
    if (_rdPath)
        [coder encodeObject:_rdPath forKey:@"logopen.filename"];
    if (_rdLogType)
        [coder encodeObject:_rdLogType forKey:@"logopen.logtype"];
    else
        [coder encodeObject:@"Text" forKey:@"logopen.logtype"];
    [coder encodeBool:_rdScrollback forKey:@"logopen.scrollback"];
    [coder encodeBool:_rdTimestamps forKey:@"logopen.timestamps"];
}

- (void) dealloc
{
    [_rdFilename setDelegate:nil];
    [_rdSpawnTextfield setDelegate:nil];
    [_configurationNibObjects release];
    [_rdSpawnPath release];
    [_rdPath release];
    [_rdLogType release];
    [super dealloc];
}

- (RDLogType *) allocNamedType:(NSString *) logType
{
    NSArray *logTypes = [[RDAtlantisMainController controller] logTypes];
    NSEnumerator *logEnum = [logTypes objectEnumerator];
    Class logWalk;
    RDLogType *result = nil;
    
    NSString* (*SendReturningString)(id, SEL) = (NSString* (*)(id, SEL))objc_msgSend;
    
    while (!result && (logWalk = [logEnum nextObject])) {
        NSString *tempString = SendReturningString(logWalk,@selector(shortTypeName));
        
        if (tempString && [tempString isEqualToString:logType]) {
            result = (RDLogType *)class_createInstance(logWalk,0);
        }
    }
    
    return result;
}


extern NSInteger scrollbackSort(id obj1, id obj2, void *context);

- (BOOL) executeForState:(AtlantisState *) state
{
    if ([state world] && ![_rdPath length]) {
        [self warnAboutConfiguration:@"Open Specific Logfile skipped: the action has no filename. Edit it in the event editor to set one." forState:state];
    }
    else if ([state world]) {
        NSString *filename =
            [_rdPath expandWithDataIn:[state data]];
            
        NSString *spawn = nil;
        if ([_rdSpawnPath length]) {
            spawn = [_rdSpawnPath expandWithDataIn:[state data]];
            // Logs use the path within the world, but a variable such as
            // %{event.spawn} gives the full path. Leave typed paths alone,
            // since a spawn can have the same name as its world.
            if (![spawn isEqualToString:_rdSpawnPath]) {
                NSString *basePath = [[state world] basePath];
                if ([spawn isEqualToString:basePath])
                    spawn = @"";
                else if ([spawn hasPrefix:[basePath stringByAppendingString:@":"]])
                    spawn = [spawn substringFromIndex:[basePath length] + 1];
            }
        }

        RDLogType *newLog = [self allocNamedType:_rdLogType];
        if (newLog) {
            [newLog initWithFilename:filename forSpawn:spawn inWorld:[state world] withOptions:nil];
            [newLog setWriteTimestamps:_rdTimestamps];
            if (![newLog openFile]) {
                [[state world] outputStatus:[NSString stringWithFormat:@"Could not open log file: %@", filename]
                                    toSpawn:spawn];
                [newLog release];
                return NO;
            }
            [[state world] addLogfile:newLog];
            
            if (_rdScrollback) {
                
                NSMutableArray *scrollbackData = nil; 
                
                if (!spawn) {
                    // Generate combined scrollback                    
                    scrollbackData = [[NSMutableArray alloc] init];

                    NSEnumerator *spawnEnum = [[state world] spawnEnumerator];
                    RDAtlantisSpawn *spawnWalk;
                    
                    while (spawnWalk = [spawnEnum nextObject]) {
                        [scrollbackData addObjectsFromArray:[spawnWalk scrollbackData]];
                    }
                    
                    [scrollbackData sortUsingFunction:scrollbackSort context:nil];
                }
                else {
                    for (RDAtlantisSpawn *spawnWalk in [[state world] spawnEnumerator]) {
                        if ([[spawnWalk internalPath] isEqualToString:spawn]) {
                            scrollbackData = [[spawnWalk scrollbackData] mutableCopy];
                            break;
                        }
                    }
                }
                
                // Write out lines
                if (scrollbackData) {
                    NSEnumerator *scrollbackEnum = [scrollbackData objectEnumerator];
                    NSAttributedString *stringWalk;
                    
                    while (stringWalk = [scrollbackEnum nextObject]) {
                        NSRange effRange;
                        NSDictionary *attrs = nil;
                        
                        if ([stringWalk length])
                            attrs = [stringWalk attributesAtIndex:0 effectiveRange:&effRange];
                        
                        NSString *lineClass = [attrs objectForKey:@"RDLineClass"];
                        
                        if ([attrs objectForKey:@"RDOmitSpan"] || (lineClass && [lineClass isEqualToString:@"console"])) {
                            [newLog writeString:[stringWalk attributedSubstringFromRange:NSMakeRange(effRange.location + effRange.length,[stringWalk length] - effRange.length)] withState:state];
                        }
                        else
                            [newLog writeString:stringWalk withState:state];
                    }
                    [scrollbackData release];
                }
            
            }
        }        
    }

    return NO;
}

- (void) controlTextDidEndEditing:(NSNotification *) notification
{
    if ([notification object] == _rdFilename) {
        [_rdPath release];
        _rdPath = [[_rdFilename stringValue] retain];
    }
    if ([notification object] == _rdSpawnTextfield && [_rdSpawnEnabled state] == NSControlStateValueOn) {
        [_rdSpawnPath release];
        _rdSpawnPath = [[_rdSpawnTextfield stringValue] retain];
    }
}

- (void) logTypeChanged:(id) sender
{
    NSInteger selected = [_rdLogTypes indexOfSelectedItem];
    NSArray *logTypes = [[RDAtlantisMainController controller] logTypes];
    if (selected < 0 || (NSUInteger)selected >= [logTypes count]) {
        return;
    }

    Class newLogType = [logTypes objectAtIndex:selected];

    NSString* (*SendReturningString)(id, SEL) = (NSString* (*)(id, SEL))objc_msgSend;

    
    NSString *newLogName = SendReturningString(newLogType,@selector(shortTypeName));
    if (newLogName && ![newLogName isEqualToString:_rdLogType]) {
        [_rdLogType release];
        _rdLogType = [newLogName retain];
    }
}

- (void) spawnEnabledChanged:(id) sender
{
    [_rdSpawnPath release];
    if ([_rdSpawnEnabled state] == NSControlStateValueOn) {
        _rdSpawnPath = [[_rdSpawnTextfield stringValue] copy];
        [_rdSpawnTextfield setEnabled:YES];    
    }
    else {
        // #94: unchecked means the whole world. The field keeps its text, so
        // checking it again restores the path. Disabling a field discards
        // text that's still being edited, so store that first.
        _rdSpawnPath = nil;
        [_rdSpawnTextfield validateEditing];
        [_rdSpawnTextfield setEnabled:NO];
    }
}

- (void) scrollbackEnabledChanged:(id) sender
{
    _rdScrollback = ([_rdLogScrollback state] == NSControlStateValueOn);
}

- (void) timestampsChanged:(id) sender
{
    _rdTimestamps = ([_rdTimestampsEnabled state] == NSControlStateValueOn);
}

- (NSView *) actionConfigurationView
{
    if (!_rdInternalConfigurationView) {
        NSArray *objects = nil;
        if (![[NSBundle mainBundle] loadNibNamed:@"ActionConf_LogOpen" owner:self topLevelObjects:&objects])
            return nil;
        _configurationNibObjects = [objects retain];
        [_rdFilename setDelegate:self];
        [_rdSpawnTextfield setDelegate:self];
    }
 
    if (_rdPath)
        [_rdFilename setStringValue:_rdPath];
    else
        [_rdFilename setStringValue:@""];

    if (_rdSpawnPath) {
        [_rdSpawnTextfield setStringValue:_rdSpawnPath];
        [_rdSpawnTextfield setEnabled:YES];
        [_rdSpawnEnabled setState:NSControlStateValueOn];
    }
    else {
        [_rdSpawnTextfield setStringValue:@""];
        [_rdSpawnTextfield setEnabled:NO];
        [_rdSpawnEnabled setState:NSControlStateValueOff];
    }
    
    if (_rdScrollback)
        [_rdLogScrollback setState:NSControlStateValueOn];
    else
        [_rdLogScrollback setState:NSControlStateValueOff];
        
    if (_rdTimestamps)
        [_rdTimestampsEnabled setState:NSControlStateValueOn];
    else
        [_rdTimestampsEnabled setState:NSControlStateValueOff];
    
    [_rdLogTypes removeAllItems];
    
    NSArray *logTypes = [[RDAtlantisMainController controller] logTypes];
    NSEnumerator *logEnum = [logTypes objectEnumerator];
    Class logWalk;
    
    NSInteger selectMe = 0;

    NSString* (*SendReturningString)(id, SEL) = (NSString* (*)(id, SEL))objc_msgSend;
    
    while (logWalk = [logEnum nextObject]) {
        NSString *result = SendReturningString(logWalk,@selector(logtypeName));
        NSString *typeName = SendReturningString(logWalk,@selector(shortTypeName));
        
        if (!result) {
            result = @"<unknown log type>";
        }
        
        [_rdLogTypes addItemWithTitle:result];        
        if (typeName && [typeName isEqualToString:_rdLogType]) {
            selectMe = [_rdLogTypes indexOfItemWithTitle:result];
        }
    }

    [_rdLogTypes selectItemAtIndex:selectMe];
 
    return _rdInternalConfigurationView;
}


@end
