//
//  AtlantisProgressSheet.m
//  Atlantis
//
//  Created by Rachel Blackman on 3/14/07.
//  Copyright 2007 Riverdark Studios. All rights reserved.
//

#import "AtlantisProgressSheet.h"


@implementation AtlantisProgressSheet {
    NSArray *_progressNibObjects;
}

- (id) init
{
    self = [super init];
    if (self) {
        NSArray *topLevelObjects = nil;
        if (![[NSBundle mainBundle] loadNibNamed:@"AtlantisProgressSheet" owner:self topLevelObjects:&topLevelObjects] ||
            !_rdProgressSheet) {
            [self release];
            return nil;
        }
        _progressNibObjects = [topLevelObjects retain];
    }
    return self;
}

- (void) dealloc
{
    if (_rdOpen)
        [self closePanel];
    [_progressNibObjects release];
    [super dealloc];
}

- (void)openPanel:(NSString *)label withMaxValue:(double)maxValue forWindow:(NSWindow *)window
{
    if (maxValue != -1) {
        [_rdProgressBar setMinValue:0];
        [_rdProgressBar setMaxValue:maxValue];
        [_rdProgressBar setIndeterminate:NO];
    }
    else {
        [_rdProgressBar setIndeterminate:YES];
    }
    [_rdProgressLabel setStringValue:label];
 
    _rdSheetSession = [NSApp beginModalSessionForWindow:window];
 
    [window beginSheet:_rdProgressSheet completionHandler:nil];
    _rdOpen = YES;
}

- (void) setMaxValue:(double) maxValue
{
    if (maxValue != -1) {
        [_rdProgressBar setMinValue:0];
        [_rdProgressBar setMaxValue:maxValue];
        [_rdProgressBar setIndeterminate:NO];
    }
    else {
        [_rdProgressBar setIndeterminate:YES];
    }
}

- (void) setLabel:(NSString *) label
{
    [_rdProgressLabel setStringValue:label];
}

- (void) setProgress:(double) newValue
{
    [_rdProgressBar setDoubleValue:newValue];
}

- (void) closePanel
{
    [NSApp endModalSession:_rdSheetSession];
    [[_rdProgressSheet sheetParent] endSheet:_rdProgressSheet];
    [_rdProgressSheet orderOut:self];
    _rdSheetSession = nil;
    _rdOpen = NO;
}

- (BOOL) modalRun
{
    [NSApp runModalSession:_rdSheetSession];
    return _rdCancelled;
} 

- (IBAction) cancelButton:(id) sender
{
    _rdCancelled = YES;
}

@end
