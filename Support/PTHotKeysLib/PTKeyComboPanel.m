//
//  PTKeyComboPanel.m
//  Protein
//
//  Created by Quentin Carnicelli on Sun Aug 03 2003.
//  Copyright (c) 2003 Quentin D. Carnicelli. All rights reserved.
//

#import "PTKeyComboPanel.h"

#import "PTHotKey.h"
#import "PTKeyCombo.h"
#import "PTKeyBroadcaster.h"
#import "PTHotKeyCenter.h"

@implementation PTKeyComboPanel {
	BOOL _sheetInProgress;
}

static id _sharedKeyComboPanel = nil;

+ (id)sharedPanel
{
	if( _sharedKeyComboPanel == nil )
	{
		_sharedKeyComboPanel = [[self alloc] init];
	}

	return _sharedKeyComboPanel;
}

- (id)init
{
    mTitleFormat = @"empty";
    mKeyName = @"empty";
	return [self initWithWindowNibName: @"PTKeyComboPanel"];
}

- (void)dealloc
{
	[[NSNotificationCenter defaultCenter] removeObserver: self];
	[mKeyName release];
	[mTitleFormat release];
	[mKeyCombo release];

	[super dealloc];
}

- (void)windowDidLoad
{
	mTitleFormat = [[mTitleField stringValue] retain];

	[[NSNotificationCenter defaultCenter]
		addObserver: self
		selector: @selector( noteKeyBroadcast: )
		name: PTKeyBroadcasterKeyEvent
		object: mKeyBcaster];
}

- (void)_refreshContents
{
    if( mComboField)
		[mComboField setStringValue: [mKeyCombo description]];
    

	if( mTitleField )
		[mTitleField setStringValue: [NSString stringWithFormat: mTitleFormat, mKeyName]];
     
}

- (void)showSheetForHotkey:(PTHotKey*)hotKey forWindow:(NSWindow*)mainWindow modalDelegate:(id)target {
	if (!mainWindow || _sheetInProgress || mainWindow.attachedSheet)
		return;

	NSWindow *sheet = [self window];
	if (!sheet)
		return;

	[sheet makeFirstResponder:mKeyBcaster];
	
	[self setKeyCombo: [hotKey keyCombo]];
	[self setKeyBindingName: [hotKey name]];
	
	_sheetInProgress = YES;
	NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
	[center addObserver:self selector:@selector(sheetParentWillClose:) name:NSWindowWillCloseNotification object:mainWindow];
	[mainWindow beginSheet:sheet completionHandler:^(NSModalResponse response) {
		[center removeObserver:self name:NSWindowWillCloseNotification object:nil];
		[sheet close];

		if (hotKey && response == NSModalResponseOK) {
			[hotKey setKeyCombo:[self keyCombo]];
			if ([target respondsToSelector:@selector(keyComboPanelEnded:)])
				[target keyComboPanelEnded:self];
		}
		_sheetInProgress = NO;
	}];
}

- (void)sheetParentWillClose:(NSNotification *)notification
{
	NSWindow *parent = [notification object];
	NSWindow *sheet = [self window];
	if (sheet.sheetParent == parent)
		[parent endSheet:sheet returnCode:NSModalResponseCancel];
}

- (void)runModalForHotKey: (PTHotKey*)hotKey {
	NSInteger resultCode;
    
    [self setKeyCombo: [hotKey keyCombo]];
	[self setKeyBindingName: [hotKey name]];
     
    resultCode = [NSApp runModalForWindow: [self window]];
	[[self window] orderOut:self];
    
	if (resultCode == NSModalResponseOK) {
        [hotKey setKeyCombo: [self keyCombo]];
		[[PTHotKeyCenter sharedCenter] updateHotKey: hotKey];
	}
}

#pragma mark -

- (void)setKeyCombo: (PTKeyCombo*)combo
{
	combo = [(combo ?: [PTKeyCombo clearKeyCombo]) retain];
	[mKeyCombo release];
	mKeyCombo = combo;
	[self _refreshContents];
}

- (PTKeyCombo*)keyCombo
{
	return mKeyCombo;
}

- (void)setKeyBindingName: (NSString*)name
{
	[name retain];
	[mKeyName release];
	mKeyName = name;
	[self _refreshContents];
}

- (NSString*)keyBindingName
{
	return mKeyName;
}

#pragma mark -

- (IBAction)ok: (id)sender {
	NSWindow *window = [self window];
	if (window.isModalPanel)
		[NSApp stopModalWithCode:NSModalResponseOK];
	else
		[window.sheetParent endSheet:window returnCode:NSModalResponseOK];
}

- (IBAction)cancel: (id)sender {
	NSWindow *window = [self window];
	if (window.isModalPanel)
		[NSApp stopModalWithCode:NSModalResponseCancel];
	else
		[window.sheetParent endSheet:window returnCode:NSModalResponseCancel];
}

- (IBAction)clear: (id)sender
{
    [self setKeyCombo: [PTKeyCombo clearKeyCombo]];
	if ([[self window] isModalPanel])
		[NSApp stopModalWithCode:NSModalResponseOK];
}

- (void)noteKeyBroadcast: (NSNotification*)note
{
	PTKeyCombo* keyCombo = [[note userInfo] objectForKey: @"keyCombo"];

	[self setKeyCombo: keyCombo];
}

@end
