//
//  MCPLocalEditor.m
//  Atlantis
//
//  Created by Rachel Blackman on 9/10/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import "MCPLocalEditor.h"
#import "RDAtlantisWorldInstance.h"
#import "MCPMessage.h"

@implementation MCPLocalEditor {
    NSArray *_rdNibObjects;
    NSString *_rdUnchangedText;     // as received or last sent
}

static NSMutableSet *s_openEditors;

+ (void) closeEditorsForWorld:(RDAtlantisWorldInstance *)world
{
    for (MCPLocalEditor *editor in [s_openEditors allObjects]) {
        if (editor->_rdWorld == world)
            [editor worldClosed];
    }
}

- (id) initForMessage:(MCPMessage *) message withWorld:(RDAtlantisWorldInstance *)world
{
    self = [super init];
    if (self) {
        // The deprecated loader retained the top-level objects for the editor's
        // lifetime. Keep them until the editor is deallocated.
        NSArray *topLevelObjects = nil;
        if ([[NSBundle mainBundle] loadNibNamed:@"MCPLocalEditor" owner:self topLevelObjects:&topLevelObjects]) {
            _rdNibObjects = [topLevelObjects retain];
            [[self window] setTitle:[message attributeText:@"name"]];
            NSString *content;
            
            NSString *type = [message attributeText:@"type"];
            if (type && [type isEqualToString:@"string"]) {
                // single-line
                content = [message attributeText:@"content"];
            }
            else {
                content = [message attributeTextLinefeed:@"content"];
            }
            if (content)
                [[[_rdTextEditor textStorage] mutableString] setString:content];            
            [_rdTextEditor setFont:[NSFont userFixedPitchFontOfSize:12.0f]];
            [self textIsUnchanged];

            if (!s_openEditors)
                s_openEditors = [[NSMutableSet alloc] init];
            [s_openEditors addObject:self];
            [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(editorWindowWillClose:)
                                                         name:NSWindowWillCloseNotification object:[self window]];
        }
        _rdOriginMessage = [message retain];
        _rdWorld = world;
        [[self window] makeKeyAndOrderFront:self];
    }
    return self;
}

- (void) dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_rdUnchangedText release];
    [_rdOriginMessage release];
    [_rdNibObjects release];
    [super dealloc];
}

- (void) showNotSent
{
    // TODO: Localize
    NSAlert *alert = [[[NSAlert alloc] init] autorelease];
    [alert setAlertStyle:NSAlertStyleWarning];
    [alert setMessageText:@"This edit wasn't sent."];
    [alert setInformativeText:@"The world isn't ready to receive it. Your text is still here. Connect and log in, then choose Send."];
    [alert beginSheetModalForWindow:[self window] completionHandler:nil];
}

- (void) textIsUnchanged
{
    [_rdUnchangedText release];
    _rdUnchangedText = [[_rdTextEditor string] copy];
}

- (void) editorWindowWillClose:(NSNotification *)notification
{
    // The window is still closing, so don't deallocate its controller yet.
    [[self retain] autorelease];
    _rdWorld = nil;
    [s_openEditors removeObject:self];
}

- (void) worldClosed
{
    _rdWorld = nil;
    // Its advice to connect again no longer applies.
    if ([[self window] attachedSheet])
        [[self window] endSheet:[[self window] attachedSheet]];
    if ([[_rdTextEditor string] isEqualToString:_rdUnchangedText]) {
        [[self window] close];
    }
    else {
        [_rdSendButton setEnabled:NO];
        // TODO: Localize
        [[self window] setSubtitle:@"World closed. This edit wasn't sent."];
    }
}

- (void) send:(id) sender
{
    // The world has closed, and the window says so.
    if (!_rdWorld)
        return;

    // #79: a disconnected world drops what it is asked to send. After a
    // reconnect, the server ignores an MCP 2.1 edit until it has a new key.
    if (![_rdWorld isConnected] || (![_rdOriginMessage compat10] && ![_rdWorld mcpNegotiated])) {
        [self showNotSent];
        return;
    }

    if ([_rdOriginMessage compat10]) {
        [_rdOriginMessage removeAttribute:@"content"];
        NSArray *paragraphs = [[_rdTextEditor textStorage] paragraphs];
        NSEnumerator *paraEnum = [paragraphs objectEnumerator];
        NSAttributedString *paraWalk = nil;
        while (paraWalk = [paraEnum nextObject]) {
            NSMutableString *tempString = [[paraWalk string] mutableCopy];
            [tempString replaceOccurrencesOfString:@"\n" withString:@"" options:0 range:NSMakeRange(0,[tempString length])];
            [tempString replaceOccurrencesOfString:@"\r" withString:@"" options:0 range:NSMakeRange(0,[tempString length])];
            [_rdOriginMessage addText:tempString toAttribute:@"content"];
            [tempString release];
        }
        
        NSString *messageString = [_rdOriginMessage messageString];
        [_rdWorld sendString:messageString];
    }
    else {
        MCPMessage *response = [[MCPMessage alloc] initWithNamespace:@"dns-org-mud-moo-simpleedit" command:@"set"];
        [response setSessionKey:[_rdWorld mcpSessionKey]];
        NSString *reference = [_rdOriginMessage attributeText:@"reference"];
        [response addText:reference toAttribute:@"reference"];
        
        NSString *type = [_rdOriginMessage attributeText:@"type"];
        [response addText:type toAttribute:@"type"];
        
        if ([type isEqualToString:@"string"]) {
            NSMutableString *tempString = [[[_rdTextEditor textStorage] string] mutableCopy];
            [tempString replaceOccurrencesOfString:@"\n" withString:@"" options:0 range:NSMakeRange(0,[tempString length])];
            [tempString replaceOccurrencesOfString:@"\r" withString:@"" options:0 range:NSMakeRange(0,[tempString length])];            
            [response addText:tempString toAttribute:@"content"];
            [tempString release];
        }
        else {
            NSArray *paragraphs = [[_rdTextEditor textStorage] paragraphs];
            NSEnumerator *paraEnum = [paragraphs objectEnumerator];
            NSAttributedString *paraWalk = nil;
            while (paraWalk = [paraEnum nextObject]) {
                NSMutableString *tempString = [[paraWalk string] mutableCopy];
                [tempString replaceOccurrencesOfString:@"\n" withString:@"" options:0 range:NSMakeRange(0,[tempString length])];
                [tempString replaceOccurrencesOfString:@"\r" withString:@"" options:0 range:NSMakeRange(0,[tempString length])];
                [response addText:tempString toAttribute:@"content"];
                [tempString release];
            }
        }        
        [response makeAttributeMultiline:@"content"];

        NSString *responseString = [response messageString];
        [_rdWorld sendString:responseString];
        [response release];
    }

    // #78: a failed write disconnects at once and drops the edit, and that can
    // close the world too. Text still waiting to go out could also be lost.
    if (!_rdWorld)
        return;
    if (![_rdWorld isConnected])
        [self showNotSent];
    else if (![_rdWorld hasUnsentOutput])
        [self textIsUnchanged];
}

- (void) cancel:(id) sender
{
    [[self window] close];
}

@end
