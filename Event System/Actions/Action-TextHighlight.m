//
//  Action-TextHighlight.m
//  Atlantis
//
//  Created by Rachel Blackman on 3/5/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import "Action-TextHighlight.h"
#import "RDStringPattern.h"
#import "AtlantisState.h"

@implementation Action_TextHighlight {
    NSArray *_configurationNibObjects;
}

#pragma mark Initialization

- (id) init
{
    self = [super init];
    if (self) {
        _rdFgColor = nil;
        _rdBgColor = nil;
    }
    return self;
}

- (id) initWithFgColor:(NSColor *)fgColor bgColor:(NSColor *)bgColor
{
    self = [self init];
    if (self) {
        if (fgColor)
            _rdFgColor = [fgColor retain];
        if (bgColor)
            _rdBgColor = [bgColor retain];
    }
    return self;
}

- (id) initWithCoder:(NSCoder *)coder
{
    self = [super initWithCoder:coder];
    if (self) {
        NSColor *fg = [coder decodeObjectForKey:@"highlight.foreground"];
        NSColor *bg = [coder decodeObjectForKey:@"highlight.background"];
        
        if (fg)
            _rdFgColor = [fg retain];
        else
            _rdFgColor = nil;
        
        if (bg)
            _rdBgColor = [bg retain];
        else
            _rdBgColor = nil;
    }
    return self;
}

- (void) encodeWithCoder:(NSCoder *) coder
{
    [super encodeWithCoder:coder];
    if (_rdFgColor)
        [coder encodeObject:_rdFgColor forKey:@"highlight.foreground"];
    if (_rdBgColor)
        [coder encodeObject:_rdBgColor forKey:@"highlight.background"];
}

- (void) dealloc
{
    [_rdFgColorPicker deactivate];
    [_rdFgColorPicker setTarget:nil];
    [_rdFgColorPicker setAction:NULL];
    [_rdFgColorActive setTarget:nil];
    [_rdFgColorActive setAction:NULL];
    [_rdBgColorPicker deactivate];
    [_rdBgColorPicker setTarget:nil];
    [_rdBgColorPicker setAction:NULL];
    [_rdBgColorActive setTarget:nil];
    [_rdBgColorActive setAction:NULL];
    [_configurationNibObjects release];
    [_rdFgColor release];
    [_rdBgColor release];
    [super dealloc];
}

#pragma mark Configuration Glue

- (void) fgColorActive:(id) sender
{
    if ([_rdFgColorActive state] == NSControlStateValueOn) {
        [_rdFgColorPicker setEnabled:YES];    
        [self fgColorChanged:sender];
    }
    else {
        [_rdFgColorPicker setEnabled:NO];
        [_rdFgColor release];
        _rdFgColor = nil;
    }
}

- (void) bgColorActive:(id) sender
{
    if ([_rdBgColorActive state] == NSControlStateValueOn) {
        [_rdBgColorPicker setEnabled:YES];    
        [self bgColorChanged:sender];
    }
    else {
        [_rdBgColorPicker setEnabled:NO];
        [_rdBgColor release];
        _rdBgColor = nil;
    }
}

- (void) fgColorChanged:(id) sender
{
    if ([_rdFgColorActive state] == NSControlStateValueOn) {
        NSColor *color = [[_rdFgColorPicker color] retain];
        [_rdFgColor release];
        _rdFgColor = color;
    }
}

- (void) bgColorChanged:(id) sender
{
    if ([_rdBgColorActive state] == NSControlStateValueOn) {
        NSColor *color = [[_rdBgColorPicker color] retain];
        [_rdBgColor release];
        _rdBgColor = color;
    }
}

- (NSView *) actionConfigurationView
{
    if (!_rdInternalConfigurationView) {
        NSArray *objects = nil;
        if (![[NSBundle mainBundle] loadNibNamed:@"ActionConf_HighlightText" owner:self topLevelObjects:&objects])
            return nil;
        _configurationNibObjects = [objects retain];
    }

    if (_rdFgColor) {
        [_rdFgColorActive setState:NSControlStateValueOn];
        [_rdFgColorPicker setEnabled:YES];
        [_rdFgColorPicker setColor:_rdFgColor];
    }
    else {
        [_rdFgColorActive setState:NSControlStateValueOff];
        [_rdFgColorPicker setEnabled:NO];
    }
    
    if (_rdBgColor) {
        [_rdBgColorActive setState:NSControlStateValueOn];
        [_rdBgColorPicker setEnabled:YES];
        [_rdBgColorPicker setColor:_rdBgColor];
    }
    else {
        [_rdBgColorActive setState:NSControlStateValueOff];
        [_rdBgColorPicker setEnabled:NO];
    }
    
    return _rdInternalConfigurationView;
}



#pragma mark Action Implementation

+ (NSString *) actionName
{
    // TODO: Localize
    return @"Text: Highlight Last Matched";
}

+ (NSString *) actionDescription
{
    // TODO: Localize
    return @"Highlight matched text in specific colors.";
}

+ (NSNumber *) validForType:(AtlantisEventType) type
{
    if (type == AtlantisTypeEvent)
        return [NSNumber numberWithBool:YES];
        
    return [NSNumber numberWithBool:NO];
}

- (BOOL) executeForState:(AtlantisState *)state
{
    NSRange resultRange;
    
    RDStringPattern *pattern = [state extraDataForKey:@"RDLastPatternMatched"];
    NSMutableAttributedString *string = [state stringData];
    
    if (!string)
        return NO;
    
    if (pattern) {    
        resultRange = [pattern stringMatch:[string string]];
    }
    else {
        resultRange = NSMakeRange(0,[string length]);
    }
    
    while (resultRange.length) {
        
        if (_rdFgColor) {
            [string addAttribute:NSForegroundColorAttributeName value:_rdFgColor range:resultRange];
        }
        
        if (_rdBgColor) {
            [string addAttribute:NSBackgroundColorAttributeName value:_rdBgColor range:resultRange];
        }                

        if (pattern)
            resultRange = [pattern stringMatch:nil];
        else
            resultRange = NSMakeRange(0,0);
    }
    
    return NO;
}

@end
