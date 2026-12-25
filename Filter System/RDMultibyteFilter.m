//
//  RDMultibyteFilter.m
//  Atlantis
//
//  Created by Jim Cheng on 6/23/26.
//

#import "RDMultibyteFilter.h"

static BOOL RDIsDoubleByteLead(unsigned char byte, CFStringEncoding encoding)
{
    switch (encoding) {
        case kCFStringEncodingShiftJIS:
        case kCFStringEncodingDOSJapanese:
        case kCFStringEncodingShiftJIS_X0213:
            // 0xA1 to 0xDF are single-byte katakana.
            return (byte >= 0x81 && byte <= 0x9F) || (byte >= 0xE0 && byte <= 0xFC);
        default:
            return (byte >= 0x81 && byte <= 0xFE);
    }
}

// The number of bytes in the character that starts at bytes[0], as far as
// the available bytes tell.
static NSUInteger RDCharacterLength(const unsigned char *bytes, NSUInteger available, CFStringEncoding encoding)
{
    if (!RDIsDoubleByteLead(bytes[0], encoding))
        return 1;
    // A lead byte before a control character or space isn't a character.
    if (available > 1 && bytes[1] < 0x30)
        return 1;
    if (encoding == kCFStringEncodingEUC_JP)
        return (bytes[0] == 0x8F) ? 3 : 2;
    if (encoding == kCFStringEncodingEUC_TW)
        return (bytes[0] == 0x8E) ? 4 : 2;
    if (encoding == kCFStringEncodingGB_18030_2000 && available > 1 && bytes[1] <= 0x39)
        return 4;
    return 2;
}

// ISO-2022-JP switches character sets with escapes. Returns where the last
// switch away from ASCII starts if it's still in effect, or where an
// unfinished escape starts, or the length when neither applies.
static NSUInteger RDShiftedTextStart(const unsigned char *bytes, NSUInteger length)
{
    NSUInteger shifted = NSNotFound;
    NSUInteger position = 0;
    while (position < length) {
        if (bytes[position] == '\n') {
            // Lines end in ASCII.
            shifted = NSNotFound;
        }
        else if (bytes[position] == 0x1B) {
            NSUInteger remaining = length - position;
            NSUInteger needed = 1;
            if (remaining == 1)
                needed = 2;
            else if (bytes[position + 1] == '(')
                needed = 3;
            else if (bytes[position + 1] == '$')
                needed = (remaining > 2 && bytes[position + 2] == '(') ? 4 : 3;
            if (needed > remaining)
                return MIN(shifted, position);
            if (needed > 1) {
                if (bytes[position + 1] == '(' && bytes[position + 2] == 'B')
                    shifted = NSNotFound;
                else if (shifted == NSNotFound)
                    shifted = position;
                position += needed;
                continue;
            }
        }
        position++;
    }
    return MIN(shifted, length);
}

// How many bytes at the end belong to a character that isn't complete yet.
// The bytes start at a character boundary, since earlier tails are held back.
static NSUInteger RDIncompleteTailLength(const unsigned char *bytes, NSUInteger length, NSStringEncoding stringEncoding)
{
    CFStringEncoding encoding = CFStringConvertNSStringEncodingToEncoding(stringEncoding);
    switch (encoding) {
        case kCFStringEncodingUTF8:
            for (NSUInteger tail = 1; tail <= MIN(length, 3); tail++) {
                unsigned char byte = bytes[length - tail];
                if ((byte & 0xC0) == 0x80)
                    continue;
                NSUInteger needed = 1;
                if (byte >= 0xC2 && byte <= 0xDF)
                    needed = 2;
                else if (byte >= 0xE0 && byte <= 0xEF)
                    needed = 3;
                else if (byte >= 0xF0 && byte <= 0xF4)
                    needed = 4;
                return (needed > tail) ? tail : 0;
            }
            return 0;

        case kCFStringEncodingShiftJIS:
        case kCFStringEncodingDOSJapanese:
        case kCFStringEncodingShiftJIS_X0213:
        case kCFStringEncodingBig5:
        case kCFStringEncodingBig5_E:
        case kCFStringEncodingBig5_HKSCS_1999:
        case kCFStringEncodingDOSChineseTrad:
        case kCFStringEncodingEUC_KR:
        case kCFStringEncodingDOSKorean:
        case kCFStringEncodingEUC_CN:
        case kCFStringEncodingGBK_95:
        case kCFStringEncodingDOSChineseSimplif:
        case kCFStringEncodingGB_18030_2000:
        case kCFStringEncodingEUC_JP:
        case kCFStringEncodingEUC_TW:
        {
            NSUInteger position = 0;
            while (position < length) {
                NSUInteger needed = RDCharacterLength(bytes + position, length - position, encoding);
                if (needed > length - position)
                    return length - position;
                position += needed;
            }
            return 0;
        }

        case kCFStringEncodingISO_2022_JP:
        case kCFStringEncodingISO_2022_JP_1:
        case kCFStringEncodingISO_2022_JP_2:
        case kCFStringEncodingISO_2022_JP_3:
            return length - RDShiftedTextStart(bytes, length);

        case kCFStringEncodingUTF16:
        case kCFStringEncodingUTF16BE:
        case kCFStringEncodingUTF16LE:
        {
            NSUInteger tail = length % 2;
            if (length - tail >= 2) {
                // Unmarked UTF-16 is big-endian here, as it is on the network.
                unsigned char high = bytes[length - tail - ((encoding == kCFStringEncodingUTF16LE) ? 1 : 2)];
                if (high >= 0xD8 && high <= 0xDB)
                    tail += 2;
            }
            return tail;
        }

        default:
            return 0;
    }
}

@implementation RDMultibyteFilter

- (id) initWithWorld:(RDAtlantisWorldInstance *)world
{
    self = [super initWithWorld:world];
    if (self) {
        _rdHoldoverBuffer = nil;
        // Bytes held for one connection don't belong to the next.
        NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
        [center addObserver:self selector:@selector(connectionChanged:) name:@"RDAtlantisConnectionDidConnectNotification" object:world];
        [center addObserver:self selector:@selector(connectionChanged:) name:@"RDAtlantisConnectionDidDisconnectNotification" object:world];
    }
    return self;
}

- (void) connectionChanged:(NSNotification *)notification
{
    [_rdHoldoverBuffer setLength:0];
}

- (void) dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_rdHoldoverBuffer release];
    [super dealloc];
}

- (void) addBytesToHoldover:(NSData *)dataBytes
{
    if (!_rdHoldoverBuffer)
        _rdHoldoverBuffer = [[NSMutableData data] retain];
        
    [_rdHoldoverBuffer appendData:dataBytes];
}

// Holds back a character split between reads until the rest of it arrives,
// so each read decodes on its own.
- (void) filterInput:(id) object
{
    if ([object isKindOfClass:[NSMutableData class]]) {
        NSMutableData *mutableData = (NSMutableData *)object;

        if ([_rdHoldoverBuffer length]) {
            [mutableData replaceBytesInRange:NSMakeRange(0, 0) withBytes:[_rdHoldoverBuffer bytes] length:[_rdHoldoverBuffer length]];
            [_rdHoldoverBuffer setLength:0];
        }

        NSUInteger length = [mutableData length];
        NSUInteger bytesToHold = RDIncompleteTailLength([mutableData bytes], length, [_rdWorld inputStringEncoding]);
        if (bytesToHold) {
            [self addBytesToHoldover:[mutableData subdataWithRange:NSMakeRange(length - bytesToHold, bytesToHold)]];
            [mutableData setLength:length - bytesToHold];
        }
    }
}

@end
