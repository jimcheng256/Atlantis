//
//  RDLogCloser.m
//  Atlantis
//
//  Created by Rachel Blackman on 2/15/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import "RDLogCloser.h"
#import "RDLogType.h"

@implementation RDLogCloser

- (id) initWithState:(AtlantisState *)state
{
    self = [super init];
    if (self) {
        _rdState = [state retain];
    }
    return self;
}

- (id) initWithHotkeyState:(RDHotkeyState *)state
{
    NSLog(@"Eek!");
    return nil;
}

- (void) dealloc
{
    [_rdLogfiles release];
    [_rdNibObjects release];
    [_rdState release];
    [super dealloc];
}

- (void) openPanel
{
    [self openPanelForWindow:[NSApp keyWindow]];
}

- (void)openPanelForWindow:(NSWindow *)parent
{
    NSArray *topLevelObjects = nil;
    if (!parent || ![[NSBundle mainBundle] loadNibNamed:@"LogClosePanel" owner:self topLevelObjects:&topLevelObjects])
        return;

    _rdNibObjects = [topLevelObjects retain];
    _rdLogfiles = [[[_rdState world] logfiles] copy];
    [_rdTableView setDataSource:self];
    [parent beginSheet:_rdCloserView completionHandler:^(NSModalResponse response) {
        [_rdTableView setDataSource:nil];
    }];
}

- (void) closeLogs:(id) sender
{
    NSIndexSet *logsToClose = [_rdTableView selectedRowIndexes];
    
    NSUInteger nextToClose = [logsToClose firstIndex];
    while (nextToClose != NSNotFound && nextToClose < [_rdLogfiles count]) {
        RDLogType *log = [_rdLogfiles objectAtIndex:nextToClose];
        if ([log isOpen])
            [[_rdState world] removeLogfile:log];
        nextToClose = [logsToClose indexGreaterThanIndex:nextToClose];
    }

    [[_rdCloserView sheetParent] endSheet:_rdCloserView];
}

- (void) cancelLogs:(id) sender
{
    [[_rdCloserView sheetParent] endSheet:_rdCloserView];
}

- (NSInteger)numberOfRowsInTableView:(NSTableView *)aTableView
{
    return [_rdLogfiles count];
}

- (id)tableView:(NSTableView *)aTableView objectValueForTableColumn:(NSTableColumn *)aTableColumn row:(NSInteger)rowIndex
{
    if ([[aTableColumn identifier] isEqualToString:@"logNum"]) {
        return [NSString stringWithFormat:@"%ld", (long)rowIndex];
    }
    else if ([[aTableColumn identifier] isEqualToString:@"logName"]) {
        RDLogType *logObj = [_rdLogfiles objectAtIndex:rowIndex];
        
        return [[logObj filename] lastPathComponent];
    }
    else if ([[aTableColumn identifier] isEqualToString:@"logType"]) {
        RDLogType *logObj = [_rdLogfiles objectAtIndex:rowIndex];
        
        return [logObj shortTypeName];    
    }
    else if ([[aTableColumn identifier] isEqualToString:@"logSpawn"]) {
        RDLogType *logObj = [_rdLogfiles objectAtIndex:rowIndex];

        NSString *spawnName = [logObj spawnPath];
        if (!spawnName)
            spawnName = @"";
        
        return spawnName;            
    }
    
    return @"<unknown error!>";
}


@end
