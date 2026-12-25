#import "../Core/AtlantisProfile.h"
//
//  RDLogOpener.m
//  Atlantis
//
//  Created by Rachel Blackman on 2/15/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import "RDLogOpener.h"
#import "RDAtlantisMainController.h"
#import "RDLogType.h"
#import "RDAtlantisSpawn.h"
#import "AtlantisProgressSheet.h"
#import <objc/message.h>
#include <errno.h>
#include <limits.h>
#include <stdlib.h>

@implementation RDLogOpener {
    NSArray *_optionNibObjects;
}

- (id) initWithState:(AtlantisState *) state
{
    self = [super init];
    if (self) {
        _rdState = [state retain];
        _rdSavePanel = nil;
    }
    return self;
}

- (id) initWithHotkeyState:(RDHotkeyState *)state
{
    NSLog(@"Eeek!");
    return nil;
}

- (void) dealloc
{
    [_rdSavePanel release];
    [_rdCurrentOptions release];
    [_optionNibObjects release];
    [_rdState release];
    [super dealloc];
}

NSInteger scrollbackSort(id obj1, id obj2, void * __nullable context)
{
    NSAttributedString *st1 = (NSAttributedString *)obj1;
    NSAttributedString *st2 = (NSAttributedString *)obj2;
    
    NSRange tempRange;
    NSDate *d1 = nil;
    NSDate *d2 = nil;

    if ([st1 length]) {
        NSDictionary *dict1 = [st1 attributesAtIndex:0 effectiveRange:&tempRange];
        d1 = [dict1 objectForKey:@"RDTimeStamp"];
    }
    if ([st2 length]) {
        NSDictionary *dict2 = [st2 attributesAtIndex:0 effectiveRange:&tempRange];
        d2 = [dict2 objectForKey:@"RDTimeStamp"];
    }
    
    if (d1 && !d2) {
        return NSOrderedDescending;
    }
    else if (!d1 && d2) {
        return NSOrderedAscending;
    }
    else {
        return [d1 compare:d2];
    }    
}

static BOOL RDLogModeForAlertResponse(NSModalResponse response, BOOL canAppend, RDLogSaveMode *mode)
{
    switch (response) {
        case NSAlertFirstButtonReturn:
            *mode = RDLogSaveModeReplace;
            return YES;
        case NSAlertThirdButtonReturn:
            if (canAppend) {
                *mode = RDLogSaveModeAppend;
                return YES;
            }
            return NO;
        default:
            return NO;
    }
}

// #70: a chosen symbolic link stands for the file it points to. Resolve it
// once, so every later check and the atomic replacement use the real file.
// Any other path, including one that doesn't exist yet, is returned as is.
static NSString *RDLogPathForChosenPath(NSString *path, NSError **error)
{
    NSFileManager *manager = [NSFileManager defaultManager];
    NSDictionary *attributes = [manager attributesOfItemAtPath:path error:NULL];
    if (![attributes[NSFileType] isEqual:NSFileTypeSymbolicLink])
        return path;

    char resolved[PATH_MAX];
    if (realpath([path fileSystemRepresentation], resolved))
        return [manager stringWithFileSystemRepresentation:resolved length:strlen(resolved)];

    if (error) {
        // TODO: Localize
        *error = [NSError errorWithDomain:NSPOSIXErrorDomain code:errno userInfo:@{
            NSFilePathErrorKey: path,
            NSLocalizedDescriptionKey: [NSString stringWithFormat:
                @"\u201C%@\u201D is a link to a file that can't be found.", [path lastPathComponent]],
            NSLocalizedRecoverySuggestionErrorKey: @"Choose another name, or fix the link in the Finder.",
        }];
    }
    return nil;
}

- (void)showLogOpenError:(NSError *)error
{
    if ([[error domain] isEqualToString:NSPOSIXErrorDomain] && !error.userInfo[NSLocalizedDescriptionKey] &&
        ([error code] == EACCES || [error code] == EPERM)) {
        // The Cocoa error names the file and its folder.
        error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileWriteNoPermissionError userInfo:error.userInfo];
    }
    if (!error)
        error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileWriteUnknownError userInfo:nil];
    NSAlert *alert = [NSAlert alertWithError:error];
    if ([NSApp keyWindow])
        [alert beginSheetModalForWindow:[NSApp keyWindow] completionHandler:nil];
    else
        [alert runModal];
}

- (void)savePanelDidEnd:(NSSavePanel *)sheet response:(NSModalResponse)response forWindow:(NSWindow *)window
{
    if (response == NSModalResponseOK) {
        NSArray *logtypes = [[RDAtlantisMainController controller] logTypes];
        NSString *filename = [[sheet URL] path];
        NSInteger selected = [_rdLogTypes indexOfSelectedItem];
        if (!filename || selected < 0 || (NSUInteger)selected >= [logtypes count])
            return;
        Class logClass = [logtypes objectAtIndex:(NSUInteger)selected];

        NSString *chosenDirectory = [filename stringByDeletingLastPathComponent];
        NSError *fileError = nil;
        filename = RDLogPathForChosenPath(filename, &fileError);
        if (!filename) {
            [self showLogOpenError:fileError];
            return;
        }
        NSDictionary *existingFile = [[NSFileManager defaultManager] attributesOfItemAtPath:filename
                                                                                       error:&fileError];
        RDLogSaveMode mode = RDLogSaveModeCreate;
        if (existingFile) {
            if (![existingFile[NSFileType] isEqual:NSFileTypeRegular]) {
                [self showLogOpenError:[NSError errorWithDomain:NSCocoaErrorDomain
                                                          code:NSFileWriteInvalidFileNameError
                                                      userInfo:@{NSFilePathErrorKey: filename}]];
                return;
            }
            BOOL canAppend = [logClass canAppendToLog];
            NSAlert *alert = [[[NSAlert alloc] init] autorelease];
            [alert setMessageText:@"A log file already exists"];
            [alert setInformativeText:[NSString stringWithFormat:@"Choose how to open %@.",
                                                                     [filename lastPathComponent]]];
            [alert addButtonWithTitle:@"Replace"];
            NSButton *cancelButton = [alert addButtonWithTitle:@"Cancel"];
            if (canAppend)
                [alert addButtonWithTitle:@"Append"];
            // Keep the destructive action on an explicit button click.
            [[[alert buttons] objectAtIndex:0] setKeyEquivalent:@""];
            [cancelButton setKeyEquivalent:@"\r"];
            if (!RDLogModeForAlertResponse([alert runModal], canAppend, &mode))
                return;
        }
        else if (![[fileError domain] isEqualToString:NSCocoaErrorDomain] ||
                 ([fileError code] != NSFileReadNoSuchFileError && [fileError code] != NSFileNoSuchFileError)) {
            [self showLogOpenError:fileError];
            return;
        }

        NSString* (*SendReturningString)(id, SEL) = (NSString* (*)(id, SEL))objc_msgSend;
        
        NSString *logtype = SendReturningString(logClass,@selector(logtypeName));
        
        if (logtype) {
            [RDAtlantisDefaults() setObject:logtype forKey:@"atlantis.logsave.type"];
        }
        [RDAtlantisDefaults() setObject:chosenDirectory forKey:@"atlantis.logsave.directory"];

        NSString *spawnPath = nil;
        if ([_rdSpawnOnlyButton state] == NSControlStateValueOn) {
            spawnPath = [[_rdState spawn] internalPath];
        }

        BOOL showTimestamps = NO;
        if ([_rdTimestampButton state] == NSControlStateValueOn) {
            showTimestamps = YES;
        }
        [RDAtlantisDefaults() setBool:([_rdTimestampButton state] == NSControlStateValueOn) forKey:@"atlantis.logsave.timestamps"];
        
        RDLogType *logger = [[[logClass alloc] initWithFilename:filename forSpawn:spawnPath
                                                       inWorld:[_rdState world] withOptions:_rdCurrentOptions] autorelease];
        [logger setWriteTimestamps:showTimestamps];
        NSError *openError = nil;
        BOOL (^exportScrollback)(void) = nil;
        if ([_rdScrollbackButton state] == NSControlStateValueOn) {
            exportScrollback = [[^{
                return [self exportScrollbackToLogger:logger forWindow:window];
            } copy] autorelease];
        }

        if ([logger openFileForSavePanelWithMode:mode existingFile:existingFile
                               exportScrollback:exportScrollback error:&openError]) {
            [[_rdState world] addLogfile:logger];
        }
        else if (![[openError domain] isEqualToString:NSPOSIXErrorDomain] ||
                 [openError code] != ECANCELED) {
            [self showLogOpenError:openError];
        }
    }
}

- (BOOL)exportScrollbackToLogger:(RDLogType *)logger forWindow:(NSWindow *)window
{
    RDAtlantisWorldInstance *world = [_rdState world];
    NSArray *spawns = nil;
    if ([world countOpenSpawns] != 1 && [_rdSpawnOnlyButton state] == NSControlStateValueOff)
        spawns = [[world spawnEnumerator] allObjects];

    NSMutableArray *scrollbackData = nil;
    AtlantisProgressSheet *progressSheet = [[AtlantisProgressSheet alloc] init];
    if (!progressSheet) {
        NSLog(@"Cannot open the scrollback export progress sheet.");
        return NO;
    }
    [progressSheet openPanel:@"Preparing log..." withMaxValue:-1 forWindow:window];

    @try {
        if (spawns) {
            scrollbackData = [[NSMutableArray alloc] init];
            for (RDAtlantisSpawn *spawn in spawns) {
                [progressSheet setLabel:[NSString stringWithFormat:@"Adding %@ to scrollback...", [spawn viewName]]];
                if ([progressSheet modalRun])
                    return NO;
                [scrollbackData addObjectsFromArray:[spawn scrollbackData]];
            }
            [progressSheet setLabel:@"Sorting combined scrollback..."];
            [scrollbackData sortUsingFunction:scrollbackSort context:nil];
        }
        else {
            scrollbackData = [[[_rdState spawn] scrollbackData] mutableCopy];
        }

        NSUInteger totalLines = [scrollbackData count];
        [progressSheet setLabel:[NSString stringWithFormat:@"Writing %lu lines...", (unsigned long)totalLines]];
        [progressSheet setMaxValue:(double)totalLines];
        [progressSheet setProgress:0];

        double progress = 0;
        for (NSAttributedString *line in scrollbackData) {
            [progressSheet setProgress:++progress];
            if ([progressSheet modalRun])
                return NO;

            NSRange effectiveRange;
            NSDictionary *attributes = nil;
            if ([line length])
                attributes = [line attributesAtIndex:0 effectiveRange:&effectiveRange];
            if ([attributes[@"RDLineClass"] isEqualToString:@"console"])
                continue;
            if (attributes[@"RDOmitSpan"])
                line = [line attributedSubstringFromRange:NSMakeRange(effectiveRange.length,
                                                                      [line length] - effectiveRange.length)];
            [logger writeString:line withState:_rdState];
        }
        return YES;
    }
    @finally {
        [scrollbackData release];
        [progressSheet closePanel];
        [progressSheet release];
    }
}

- (void) resyncButton
{
    NSArray *logtypes = [[RDAtlantisMainController controller] logTypes];
    Class logClass = [logtypes objectAtIndex:[_rdLogTypes indexOfSelectedItem]];

    BOOL (*SendReturningBool)(id, SEL) = (BOOL (*)(id, SEL))objc_msgSend;
    
    if(SendReturningBool(logClass,@selector(supportsOptions))) {
        [_rdOptionsButton setEnabled:YES];
    }
    else {
        [_rdOptionsButton setEnabled:NO];    
    }
}

- (void) logTypeChanged:(id) sender
{
    [_rdCurrentOptions release];
    _rdCurrentOptions = nil;
    [self resyncButton];
}

- (void) logTypeOptions:(id) sender
{
    NSArray *logtypes = [[RDAtlantisMainController controller] logTypes];
    Class logClass = [logtypes objectAtIndex:[_rdLogTypes indexOfSelectedItem]];

    RDLogType *tempLog = [[logClass alloc] init];

    NSDictionary *newOptions = [tempLog configureOptions:_rdCurrentOptions];
    
    if (newOptions != _rdCurrentOptions) {
        [_rdCurrentOptions release];
        _rdCurrentOptions = [newOptions retain];
    }
    [tempLog release];
}

- (BOOL) openPanel
{
    if (_rdSavePanel)
        return NO;

    RDAtlantisWorldInstance *world = [_rdState world];
    NSWindow *window = [NSApp keyWindow];
    if (!world || ![window isKindOfClass:[RDNestedViewWindow class]]) {
        NSLog(@"Cannot open the log save dialog without an active world window.");
        return NO;
    }
    id selectedView = [[(RDNestedViewWindow *)window displayView] selectedView];
    if (![selectedView isKindOfClass:[RDAtlantisSpawn class]] ||
        [(RDAtlantisSpawn *)selectedView world] != world) {
        NSLog(@"Cannot open the log save dialog because the key window does not show the active world.");
        return NO;
    }

    NSArray *topLevelObjects = nil;
    if ([[NSBundle mainBundle] loadNibNamed:@"LogOptionPanel" owner:self topLevelObjects:&topLevelObjects])
    {
        [_optionNibObjects release];
        _optionNibObjects = [topLevelObjects retain];
        [_rdSpawnOnlyButton setState:NSControlStateValueOff];
        [_rdScrollbackButton setState:NSControlStateValueOff];
        [_rdTimestampButton setState:NSControlStateValueOff];
        [_rdLogTypes removeAllItems];
        _rdCurrentOptions = nil;
        
        NSEnumerator *logtypeEnum = [[[RDAtlantisMainController controller] logTypes] objectEnumerator];
        Class logWalk;
        
        NSString *lastType = 
            [RDAtlantisDefaults() objectForKey:@"atlantis.logsave.type"];

        NSString* (*SendReturningString)(id, SEL) = (NSString* (*)(id, SEL))objc_msgSend;
        
        while (logWalk = [logtypeEnum nextObject]) {
            if (logWalk) {
                NSString *result = SendReturningString(logWalk,@selector(logtypeName));
                
                if (!result) {
                    result = @"<unknown log type>";
                }
                
                [_rdLogTypes addItemWithTitle:result];
            }            
         }
         
        if (lastType) {
            [_rdLogTypes selectItemWithTitle:lastType];
        }
        [self resyncButton];        
        
        BOOL lastTimestamp = [RDAtlantisDefaults() boolForKey:@"atlantis.logsave.timestamps"];
        if (lastTimestamp) {
            [_rdTimestampButton setState:NSControlStateValueOn];
        }
        
        _rdSavePanel = [[NSSavePanel savePanel] retain];
        [_rdSavePanel setAccessoryView:_rdOptionsView];
        NSString *lastDirectory = [RDAtlantisDefaults() objectForKey:@"atlantis.logsave.directory"];
        if (!lastDirectory)
            lastDirectory = RDAtlantisDefaultLogDirectory();
        [_rdSavePanel setDirectoryURL:[NSURL fileURLWithPath:lastDirectory isDirectory:YES]];
        void (^completion)(NSModalResponse) = ^(NSModalResponse result) {
            [_rdSavePanel orderOut:self];
            [self savePanelDidEnd:_rdSavePanel response:result forWindow:window];
            [_rdSavePanel setAccessoryView:nil];
            [_rdSavePanel release];
            _rdSavePanel = nil;
            [_rdCurrentOptions release];
            _rdCurrentOptions = nil;
        };
        [_rdSavePanel beginSheetModalForWindow:window completionHandler:completion];
        return YES;
    }
    else
        return NO;
    
}

@end
