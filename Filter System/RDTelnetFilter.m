#import "../Core/AtlantisProfile.h"
//
//  RDTelnetFilter.m
//  Atlantis
//
//  Created by Rachel Blackman on 2/12/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import "RDTelnetFilter.h"
#define TELOPTS
#define TELCMDS
#include <arpa/telnet.h>
#define TELOPT_CHARSET 42
#define TELOPT_COMPRESS 85
#define TELOPT_COMPRESS2 86

#define TELOPT_MSDP 69
#define MSDP_VAR 1
#define MSDP_VAL 2
#define MSDP_OPEN 3
#define MSDP_CLOSE 4


#define ESC 24

#define TQ_NO               0
#define TQ_YES              1
#define TQ_WANTNO           2
#define TQ_WANTYES          3
#define TQ_EMPTY            NO
#define TQ_OPPOSITE         YES



@implementation TelnetData

- (id) init
{
    memset(&local[0],0,sizeof(unsigned char) * 256);
    memset(&remote[0],0,sizeof(unsigned char) * 256);
    
    memset(&local[0],TQ_EMPTY,sizeof(unsigned char) * 256);
    memset(&remote[0],TQ_EMPTY,sizeof(unsigned char) * 256);
    
    return self;
}

- (void) clear
{
    memset(&local[0],0,sizeof(unsigned char) * 256);
    memset(&remote[0],0,sizeof(unsigned char) * 256);
    
    memset(&local[0],TQ_EMPTY,sizeof(unsigned char) * 256);
    memset(&remote[0],TQ_EMPTY,sizeof(unsigned char) * 256);
}

@end

enum ScanStates { scanNormal, scanIAC, scanWILL, scanWONT, scanDO, scanDONT, scanSB, scanSBdata, scanSBIAC };

// #26: a command or subnegotiation can span reads, so the parser keeps
// its position here until the sequence ends or the connection changes.
@interface RDTelnetFilter () {
    int                 _rdParseState;
    unsigned char       _rdSubnegOption;
    NSMutableData *     _rdSubnegData;
}
@end

@interface RDTelnetFilter (Private)
- (void) resetParser;
- (void) resendNaws;
- (void) screenUpdated:(NSNotification *) notification;
- (void) worldConnected:(NSNotification *) notification;
- (void) worldDisconnected:(NSNotification *) notification;
- (void) nopTimerFired:(NSTimer *) timer;
@end

@implementation RDTelnetFilter

- (id) initWithWorld:(RDAtlantisWorldInstance *)world
{
    self = [super initWithWorld:world];
    if (self) {
        telnetSessionData = [[TelnetData alloc] init];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(screenUpdated:) name:@"RDAtlantisMainScreenDidChangeNotification" object:[self world]];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(worldConnected:) name:@"RDAtlantisConnectionDidConnectNotification" object:[self world]];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(worldDisconnected:) name:@"RDAtlantisConnectionDidDisconnectNotification" object:[self world]];
        _rdNopTimer = nil;
        mudPrompted = NO;
        _rdSubnegData = [[NSMutableData alloc] init];
        _rdParseState = scanNormal;
    }    
    return self;
}

- (void) dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    if (_rdNopTimer) {
        [_rdNopTimer invalidate];
        [_rdNopTimer release];
    }
    [telnetSessionData release];
    [_rdSubnegData release];
    [super dealloc];
}

- (void) sendState:(unsigned char)state forOption:(unsigned char)option
{
    char response[3] = { IAC, state, option };
    
    [[self world] sendDataRaw:[NSData dataWithBytes:response length:3]];
}

- (BOOL) prefersOption:(unsigned char)option
{
    switch(option) {
        case TELOPT_BINARY:
        case TELOPT_SGA:
        case TELOPT_NAWS:
        case TELOPT_TTYPE:
        case TELOPT_CHARSET:
        case TELOPT_ECHO:
            return YES;
        
        case TELOPT_COMPRESS2:
            return [RDAtlantisDefaults() boolForKey:@"atlantis.network.compress"];
            
        case TELOPT_TM:
        case TELOPT_SNDLOC:
        case TELOPT_EOR:
        case TELOPT_EXOPL:
        case TELOPT_COMPRESS:
        case TELOPT_MSDP:
            return NO;            
    }
    
    return NO;
}

- (void) sendSuboption:(unsigned char)option withData:(NSData *)data
{
    unsigned char start[3] = { IAC, SB, option };
    unsigned char end[2] = { IAC, SE };
    
    NSMutableData *endResult = [NSMutableData dataWithCapacity:[data length] + 5];
    [endResult appendBytes:start length:3];
    [endResult appendData:data];
    [endResult appendBytes:end length:2];
    
    [[self world] sendDataRaw:endResult];
}

- (void) resendNaws
{
    NSMutableData *terminfo = [NSMutableData data];
    
    UInt16 width = (UInt16)[[self world] mainScreenWidth];
    UInt16 height = (UInt16)[[self world] mainScreenHeight];
    
    unsigned char tbyte = (width & 0xFF00) >> 8;
    [terminfo appendBytes:&tbyte length:1];
    if (tbyte == 0xFF) {
        [terminfo appendBytes:&tbyte length:1];
    }
    
    tbyte = width & 0xFF;
    [terminfo appendBytes:&tbyte length:1];
    if (tbyte == 0xFF) {
        [terminfo appendBytes:&tbyte length:1];
    }                
    
    tbyte = (height & 0xFF00) >> 8;
    [terminfo appendBytes:&tbyte length:1];
    if (tbyte == 0xFF) {
        [terminfo appendBytes:&tbyte length:1];
    }                
    
    tbyte = height & 0xFF;
    [terminfo appendBytes:&tbyte length:1];
    if (tbyte == 0xFF) {
        [terminfo appendBytes:&tbyte length:1];
    }
    
    [self sendSuboption:TELOPT_NAWS withData:terminfo];
    
}

- (void) screenUpdated:(NSNotification *) notification
{
    if (telnetSessionData->local[TELOPT_NAWS] == TQ_YES) {
        [self resendNaws];
    }
}

- (void) resetParser
{
    _rdParseState = scanNormal;
    _rdSubnegOption = 0;
    [_rdSubnegData setLength:0];
}

- (void) worldConnected:(NSNotification *) notification
{
    [self resetParser];
    ttypeCycle = 0;
    [telnetSessionData clear];
    int keepalive = [[[self world] preferenceForKey:@"atlantis.network.keepalive"] intValue];
    if ((keepalive == 1) || (keepalive == 2)) {
        [self performSelector:@selector(beginFiringNops) withObject:nil afterDelay:30];
    }
    int serverType = [[[self world] preferenceForKey:@"atlantis.world.codebase"] intValue];
    if ((serverType == AtlantisServerMud) || (serverType == AtlantisServerIRE))
        mudProtocol = YES;
    else 
        mudProtocol = NO;
}

- (void) worldDisconnected:(NSNotification *) notification
{
    [self resetParser];
    if (_rdNopTimer) {
        [_rdNopTimer invalidate];
        [_rdNopTimer release];
        _rdNopTimer = nil;
    }
}

- (void) nopTimerFired:(NSTimer *) timer
{
    int keepalive = [[[self world] preferenceForKey:@"atlantis.network.keepalive"] intValue];
    NSMutableData *tempdata = [NSMutableData data];
    
    if ((keepalive == 0) || (keepalive == 1)) {             
        unsigned char tempchar = IAC;
        [tempdata appendBytes:&tempchar length:1];
        tempchar = NOP;
        [tempdata appendBytes:&tempchar length:1];
        [[self world] sendDataRaw:tempdata];
    }
    else if (keepalive == 2) {
        unsigned char tempchar = '\n';
        [tempdata appendBytes:&tempchar length:1];
        [[self world] sendDataRaw:tempdata];
    }
}

- (void) beginFiringNops
{
    int keepalive = [[[self world] preferenceForKey:@"atlantis.network.keepalive"] intValue];
    if (!_rdNopTimer && (keepalive != 3)) {
        _rdNopTimer = [[NSTimer scheduledTimerWithTimeInterval:60 target:self selector:@selector(nopTimerFired:) userInfo:nil repeats:YES] retain];    
    }
}

- (void) respondToCharsetRequest:(NSData *)data
{
    const unsigned char *bytes = [data bytes];
    NSUInteger length = [data length];
    NSUInteger separator = 1;

    // RFC 2066 permits a translation-table marker before the separator.
    // Atlantis selects a named encoding and does not negotiate a table.
    static const char tableMarker[] = "[TTABLE]";
    if (length >= 1 + sizeof(tableMarker) - 1 &&
        !memcmp(bytes + 1, tableMarker, sizeof(tableMarker) - 1)) {
        separator += sizeof(tableMarker); // The marker is followed by a version byte.
    }

    NSString *selectedName = nil;
    NSStringEncoding selectedEncoding = 0;
    NSStringEncoding currentEncoding = [[self world] stringEncoding];
    int selectedPriority = -1;
    if (length > separator + 1) {
        NSUInteger start = separator + 1;
        for (NSUInteger end = start; end <= length; end++) {
            if (end < length && bytes[end] != bytes[separator])
                continue;

            NSString *name = [[[NSString alloc] initWithBytes:bytes + start
                                                       length:end - start
                                                     encoding:NSASCIIStringEncoding] autorelease];
            start = end + 1;
            if (![name length])
                continue;
            CFStringEncoding encoding = CFStringConvertIANACharSetNameToEncoding((CFStringRef)name);
            if (encoding == kCFStringEncodingInvalidId)
                continue;

            NSStringEncoding candidate = CFStringConvertEncodingToNSStringEncoding(encoding);
            int priority = 0;
            if (candidate == NSUTF8StringEncoding)
                priority = 3;
            else if (candidate == NSASCIIStringEncoding)
                priority = 2;
            else if (candidate == currentEncoding)
                priority = 1;

            if (priority > selectedPriority) {
                selectedName = name;
                selectedEncoding = candidate;
                selectedPriority = priority;
            }
            if (candidate == NSUTF8StringEncoding)
                break;
        }
    }

    uint8_t qualifier = selectedName ? 2 : 3; // ACCEPTED or REJECTED
    NSMutableData *reply = [NSMutableData dataWithBytes:&qualifier length:1];
    if (selectedName)
        [reply appendData:[selectedName dataUsingEncoding:NSASCIIStringEncoding]];
    [self sendSuboption:TELOPT_CHARSET withData:reply];
    if (selectedName)
        [[self world] applyNegotiatedStringEncoding:selectedEncoding];
}

- (void) processSuboption:(unsigned char)option withData:(NSData *)data
{
    unsigned const char *tdata = [data bytes];
 
    switch (option) {
        case TELOPT_CHARSET:
            if ([data length] && *tdata == 1) // REQUEST
                [self respondToCharsetRequest:data];
            break;

        case TELOPT_TTYPE:
        {
            if ([data length] == 1 && *tdata == TELQUAL_SEND) {
                // Atlantis is a MUD client without a canonical terminfo entry.
                // Report xterm-256color for broad compatibility and advertise
                // Truecolor separately through MTTS.
                // Repeat the final MTTS response to mark the end of the list.
                // 269 = ANSI (1) + UTF-8 (4) + 256 colors (8) + Truecolor (256).
                static const char * const terminalTypes[] = {
                    "Atlantis", "xterm-256color", "MTTS 269", "MTTS 269"
                };
                const char *termname = terminalTypes[ttypeCycle];
                unsigned char qualifier = TELQUAL_IS;
                NSMutableData *terminfo = [NSMutableData dataWithBytes:&qualifier length:1];
                [terminfo appendBytes:termname length:strlen(termname)];
                ttypeCycle = (ttypeCycle + 1) % (sizeof(terminalTypes) / sizeof(terminalTypes[0]));
                [self sendSuboption:TELOPT_TTYPE withData:terminfo];
            }
        }
            break;

        case TELOPT_NAWS:
        {
            if (*tdata == TELQUAL_SEND) {
                [self resendNaws];
            }
        }
            break;
        
        case TELOPT_COMPRESS2:
        {
            [[self world] compress:YES];            
        }
            break;
            
        case TELOPT_MSDP:
        {
        
        }
            break;
    }
}

- (BOOL) supportsOption:(unsigned char)option
{
    switch (option) {
        case TELOPT_BINARY:
        case TELOPT_SGA:
        case TELOPT_NAWS:
        case TELOPT_TTYPE:
        case TELOPT_EOR:
        case TELOPT_ECHO:
        case TELOPT_CHARSET:
            return YES;
            
        case TELOPT_MSDP:
        case TELOPT_TM:
        case TELOPT_SNDLOC:
        case TELOPT_TSPEED:
        case TELOPT_LFLOW:
        case TELOPT_LINEMODE:
        case TELOPT_COMPRESS:
        case TELOPT_COMPRESS2:
            return NO;
    }
    
    return NO;
}

const unsigned char * findCharInBlock(const unsigned char needle, const unsigned char *haystack, unsigned long length)
{
    const unsigned char *result = NULL;
    const unsigned char *ptr = haystack;
    
    if (!ptr || !haystack)
        return NULL;
    
    while (!result && (ptr < (haystack + length))) {
        if (*ptr == needle) 
            result = ptr;
        else
            ptr++;
    }
    
    return result;
}

- (void) filterOutput:(id)object
{
    if ([object isKindOfClass:[NSMutableData class]])
    {
        const unsigned char *scandata = [object bytes];
        unsigned long length = [(NSData *)object length];

        NSMutableData *finalData = [NSMutableData dataWithCapacity:(length * 2)];
        NSMutableData *realData = (NSMutableData *)object;
        const unsigned char *ptr = findCharInBlock(IAC,scandata,length);
        const unsigned char *lastPtr = scandata;
        const unsigned char *endmark = scandata + length;
        const unsigned char escapedIAC[2] = { IAC, IAC };

        // Telnet sends a 0xFF data byte as IAC IAC.
        while (ptr) {
            [finalData appendBytes:lastPtr length:(ptr - lastPtr)];
            [finalData appendBytes:escapedIAC length:2];
            lastPtr = ptr + 1;
            ptr = findCharInBlock(IAC,lastPtr,(endmark - lastPtr));
        }
        [finalData appendBytes:lastPtr length:(endmark - lastPtr)];
        [realData setLength:0];
        [realData appendData:finalData];
    }
}

- (void) filterInput:(id)object
{
    if ([object isKindOfClass:[NSMutableData class]]) 
    {
        unsigned char promptMark[] = { '\x1b', '[', '1', 'a', '\n' };
        const unsigned char *scandata = [object bytes];
        unsigned long length = [(NSData *)object length];
        
        const unsigned char *ptr = NULL;
        
        // A read without IAC is plain text unless it continues a sequence.
        if ((_rdParseState != scanNormal) || findCharInBlock(IAC,scandata,length)) {
            NSMutableData *final = [NSMutableData dataWithCapacity:length + 4];
            
            const unsigned char *endmark = scandata + length;
            const unsigned char *lastMarker = NULL;
            ptr = scandata;
            
            while (ptr && (ptr < endmark)) {
                
                switch (_rdParseState) {
                    case scanNormal:
                    {
                        lastMarker = ptr;
                        ptr = findCharInBlock(IAC,ptr,endmark - ptr);
                        if (ptr) {
                            _rdParseState = scanIAC;
                            if (ptr != lastMarker) {
                                [final appendBytes:lastMarker length:(ptr - lastMarker)];
                            }
                        }
                        else {
                            ptr = endmark;
                            if (lastMarker < endmark) {
                                [final appendBytes:lastMarker length:(endmark - lastMarker)];
                            }
                        }
                    }
                        break;
                        
                    case scanIAC:
                    {                        
                        switch(*ptr) {
                            case IAC: [final appendBytes:ptr length:1]; _rdParseState = scanNormal; break;
                            case DONT: _rdParseState = scanDONT; break;
                            case DO: _rdParseState = scanDO; [self beginFiringNops]; break;
                            case WILL: _rdParseState = scanWILL; break;
                            case WONT: _rdParseState = scanWONT; break;
                            case NOP: _rdParseState = scanNormal; break; // Yay, we support MUX keepalive
                            case SB: _rdParseState = scanSB; break;
                            case GA: [final appendBytes:&promptMark length:5]; _rdParseState = scanNormal; break; // Longer term, fix this!
                            case EOR: [final appendBytes:&promptMark length:5]; _rdParseState = scanNormal; break; // No newline here.
                            default: _rdParseState = scanNormal; break; // Ignore DM and other commands without an option.
                        }
                    }
                        break;
                                                
                    case scanWILL:
                    {
                        switch (telnetSessionData->remote[*ptr]) {
                            case TQ_NO:
                                if ([self prefersOption:*ptr]) {
                                    telnetSessionData->remote[*ptr] = TQ_YES;
                                    [self sendState:DO forOption:*ptr];
                                    if (*ptr == TELOPT_NAWS) {
                                        [self resendNaws];
                                    }
                                }
                                else {
                                    [self sendState:DONT forOption:*ptr];
                                }
                                _rdParseState = scanNormal;
                                break;
                                
                            case TQ_YES: 
                                [self sendState:DO forOption:*ptr];
                                _rdParseState = scanNormal;
                                break; // We... already told them yes.  But what the heck
                                
                            case TQ_WANTNO:
                                // This is seriously wrong.  Warn?
                                if (telnetSessionData->remoteQ[*ptr] == TQ_EMPTY)
                                    telnetSessionData->remote[*ptr] = TQ_NO;
                                else
                                    telnetSessionData->remote[*ptr] = TQ_YES;
                                _rdParseState = scanNormal;
                                break;
                                
                            case TQ_WANTYES:
                                if (telnetSessionData->remoteQ[*ptr] == TQ_EMPTY) 
                                    telnetSessionData->remote[*ptr] = TQ_YES;
                                else {
                                    telnetSessionData->remote[*ptr] = TQ_WANTNO;
                                    telnetSessionData->remoteQ[*ptr] = TQ_EMPTY;
                                }
                                    _rdParseState = scanNormal;
                                    break;
                        }
                    }
                        break;
                        
                    case scanWONT:
                    {
                        switch (telnetSessionData->remote[*ptr]) {
                            case TQ_NO:
                                //[self sendState:DONT forOption:*ptr];                            
                                _rdParseState = scanNormal;
                                break;
                                
                            case TQ_YES:
                                telnetSessionData->remote[*ptr] = TQ_NO;
                                [self sendState:DO forOption:*ptr];
                                _rdParseState = scanNormal;
                                break;
                                
                            case TQ_WANTNO:
                                if (telnetSessionData->remoteQ[*ptr] == TQ_EMPTY)
                                    telnetSessionData->remote[*ptr] = TQ_NO;
                                else {
                                    telnetSessionData->remote[*ptr] = TQ_WANTYES;
                                    telnetSessionData->remoteQ[*ptr] = TQ_EMPTY;
                                    [self sendState:DO forOption:*ptr];
                                }
                                _rdParseState = scanNormal;
                                    break;
                                
                            case TQ_WANTYES:
                                if (telnetSessionData->remoteQ[*ptr] == TQ_EMPTY)
                                    telnetSessionData->remote[*ptr] = TQ_NO;
                                else {
                                    telnetSessionData->remote[*ptr] = TQ_NO;
                                    telnetSessionData->remoteQ[*ptr] = TQ_EMPTY;
                                }
                                _rdParseState = scanNormal;
                                    break;
                        }

                    }
                        break;
                        
                    case scanDO:
                    {
                        switch(telnetSessionData->local[*ptr]) {
                            case TQ_NO:
                                if ([self supportsOption:*ptr]) {
                                    telnetSessionData->local[*ptr] = TQ_YES;
                                    [self sendState:WILL forOption:*ptr];
                                    if (*ptr == TELOPT_NAWS) {
                                        [self resendNaws];
                                    }
                                }
                                else {
                                    [self sendState:WONT forOption:*ptr];
                                }
                                _rdParseState = scanNormal;
                                break;
                                
                            case TQ_YES:
                                [self sendState:WILL forOption:*ptr];
                                _rdParseState = scanNormal;
                                break;
                                
                            case TQ_WANTNO:
                                // This... is wrong
                                if (telnetSessionData->localQ[*ptr] == TQ_EMPTY)
                                    telnetSessionData->local[*ptr] = TQ_NO;
                                else
                                    telnetSessionData->local[*ptr] = TQ_YES;
                                _rdParseState = scanNormal;
                                break;
                                
                            case TQ_WANTYES:
                                if (telnetSessionData->localQ[*ptr] == TQ_EMPTY)
                                    telnetSessionData->local[*ptr] = TQ_YES;
                                else {
                                    telnetSessionData->local[*ptr] = TQ_WANTNO;
                                    telnetSessionData->localQ[*ptr] = TQ_EMPTY;
                                    [self sendState:WONT forOption:*ptr];
                                }
                                _rdParseState = scanNormal;
                                    
                        }
                    }
                        break;
                        
                    case scanDONT:
                    {
                        if (*ptr == TELOPT_TTYPE)
                            ttypeCycle = 0;
                        switch (telnetSessionData->local[*ptr]) {
                            case TQ_NO:
                                // For the sake of mutant implementations, we
                                // do not send in this case.
                                // [self sendState:WONT forOption:*ptr];
                                _rdParseState = scanNormal;
                                break;
                            case TQ_YES:
                                telnetSessionData->local[*ptr] = TQ_NO;
                                [self sendState:WONT forOption:*ptr];
                                _rdParseState = scanNormal;
                                break;
                                
                            case TQ_WANTNO:
                                if (telnetSessionData->localQ[*ptr] == TQ_EMPTY)
                                    telnetSessionData->local[*ptr] = TQ_NO;
                                else {
                                    telnetSessionData->local[*ptr] = TQ_NO;
                                    telnetSessionData->localQ[*ptr] = TQ_EMPTY;
                                    [self sendState:WILL forOption:*ptr];
                                }
                                    _rdParseState = scanNormal;
                                    break;
                                
                            case TQ_WANTYES:
                                if (telnetSessionData->localQ[*ptr] == TQ_EMPTY)
                                    telnetSessionData->local[*ptr] = TQ_NO;
                                else {
                                    telnetSessionData->local[*ptr] = TQ_NO;
                                    telnetSessionData->localQ[*ptr] = TQ_EMPTY;
                                }
                                    _rdParseState = scanNormal;
                                    break;
                                
                        }
                    }
                        break;
                        
                    case scanSB:
                    {
                        _rdParseState = scanSBdata;
                        _rdSubnegOption = *ptr;
                        [_rdSubnegData setLength:0];
                    }
                        break;
                        
                    case scanSBdata:
                    {
                        if (*ptr == IAC)
                            _rdParseState = scanSBIAC;
                        else
                            [_rdSubnegData appendBytes:ptr length:1];
                    }
                        break;
                        
                    case scanSBIAC:
                    {
                        if (*ptr == IAC) {
                            [_rdSubnegData appendBytes:ptr length:1];
                        }
                        else if (*ptr == SE) {
                            if (_rdSubnegOption == TELOPT_COMPRESS2) {
                                NSMutableData *compressHolderData = [NSMutableData data];
                                
                                [compressHolderData appendBytes:(ptr + 1) length:(endmark - (ptr + 1))];
                                [[self world] addBytesToCompress:compressHolderData];
                                [(NSMutableData *)object setLength:0];
                                [(NSMutableData *)object appendData:final];
                                ptr = endmark;
                            }
                            [self processSuboption:_rdSubnegOption withData:_rdSubnegData];
                            _rdParseState = scanNormal;
                        }
                        else {
                            // A command other than SE ends the malformed
                            // subnegotiation. Discard it and handle the command.
                            [_rdSubnegData setLength:0];
                            _rdParseState = scanIAC;
                            continue;
                        }
                    }
                        
                }
                
                ptr++;
            }
            [(NSMutableData *)object setLength:0];
            [(NSMutableData *)object appendData:final];
        }
    }
}

@end
