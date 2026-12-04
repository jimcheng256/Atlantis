//
//  RenameWindowPanel.m
//  Atlantis
//
//  Created by Rachel Blackman on 3/14/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import "RenameWindowPanel.h"

#import <objc/runtime.h>

static char RenameWindowPanelKey;

@implementation RenameWindowPanel {
    NSArray *_nibObjects;
}

+ (void) presentForWindow:(RDNestedViewWindow *)window
{
    if (window.attachedSheet || objc_getAssociatedObject(window, &RenameWindowPanelKey))
        return;

    RenameWindowPanel *controller = [[self alloc] init];
    if (controller) {
        objc_setAssociatedObject(window, &RenameWindowPanelKey, controller, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [controller renameForWindow:window];
        [controller release];
    }
}

- (instancetype) init
{
    self = [super init];
    if (self) {
        NSArray *objects = nil;
        if (![[NSBundle mainBundle] loadNibNamed:@"RenameWindowPicker" owner:self topLevelObjects:&objects]) {
            [self release];
            return nil;
        }
        _nibObjects = [objects retain];
        _rdRenamePanel.movable = NO;
        _rdRenamePanel.delegate = self;
    }
    return self;
}

- (void) dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    _rdRenamePanel.delegate = nil;
    [_nibObjects release];
    [super dealloc];
}

- (void) renameForWindow:(RDNestedViewWindow *)window
{
    NSString *windowUID = [window windowUID];
    NSString *titleKey = [NSString stringWithFormat:@"lemuria.windowName.%@", windowUID];
    NSString *title = [[NSUserDefaults standardUserDefaults] stringForKey:titleKey];
    [_rdRenameText setStringValue:title ?: [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleName"]];

    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self selector:@selector(parentWillClose:) name:NSWindowWillCloseNotification object:window];
    [window beginSheet:_rdRenamePanel completionHandler:^(NSModalResponse response) {
        [center removeObserver:self name:NSWindowWillCloseNotification object:window];
        if (response == NSModalResponseOK) {
            RDNestedViewManager *manager = [RDNestedViewManager manager];
            if ([manager windowForUID:windowUID] == window)
                [manager renameWindow:window withTitle:[_rdRenameText stringValue]];
        }

        [_rdRenamePanel orderOut:self];
        objc_setAssociatedObject(window, &RenameWindowPanelKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }];
}

- (void) parentWillClose:(NSNotification *)notification
{
    [self cancel:notification];
}

- (BOOL) windowShouldClose:(NSWindow *)window
{
    [self cancel:window];
    return NO;
}

- (IBAction) rename:(id) sender
{
    NSWindow *parent = _rdRenamePanel.sheetParent;
    [parent endSheet:_rdRenamePanel returnCode:NSModalResponseOK];
}

- (IBAction) cancel:(id) sender
{
    NSWindow *parent = _rdRenamePanel.sheetParent;
    [parent endSheet:_rdRenamePanel returnCode:NSModalResponseCancel];
}

@end
