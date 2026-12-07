//
//  RDCompressionFilter.m
//  Atlantis
//
//  Created by Rachel Blackman on 4/8/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import "RDCompressionFilter.h"
#import <zlib.h>

#define RD_INFLATE_CHUNK      (16 * 1024)
#define RD_INFLATE_MAX_INPUT  (64 * 1024)

static NSInteger RDLiveZlibAllocations = 0;

NSInteger RDCompressionFilterLiveZlibAllocations(void)
{
    return RDLiveZlibAllocations;
}

@interface RDCompressionFilter (Private)
- (void) compressTimerFired:(NSTimer *)timer;
- (void) endStream;
@end

@implementation RDCompressionFilter

- (id) initWithWorld:(RDAtlantisWorldInstance *)world
{
    self = [super initWithWorld:world];
    if (self) {
        _rdStream = NULL;
        _rdHoldoverBuffer = nil;
        _rdCatchupTimer = nil;
    }    
    return self;
}

- (void) dealloc
{
    [self endStream];
    [_rdCatchupTimer invalidate];
    [_rdCatchupTimer release];
    [_rdHoldoverBuffer release];
    [super dealloc];
}

void * zlib_calloc(void *opaque, unsigned int items, unsigned int size)
{
    void *result = calloc(items, size);
    if (result)
        RDLiveZlibAllocations++;
    return result;
}

void zlib_free(void *opaque, void *data)
{
    if (data) {
        RDLiveZlibAllocations--;
        free(data);
    }
}

// #27: every path that stops decompressing ends the stream here, once.
- (void) endStream
{
    if (_rdStream) {
        inflateEnd(_rdStream);
        free(_rdStream);
        _rdStream = NULL;
    }
}

- (void) compressTimerFired:(NSTimer *)timer
{
    if ([[self world] isConnected]) {
        if ([_rdHoldoverBuffer length]) {
            NSMutableData *tempData = [[NSMutableData alloc] init];
            [self filterInput:tempData];
            if ([[self world] isConnected]) {
                [[self world] handleData:tempData afterFilter:self];
            }
            [tempData release];
        }
    }
}

- (void) worldWasRefreshed
{
    BOOL oldCompress = _rdCompress;
    _rdCompress = [[self world] isCompressing];
    
    if (oldCompress != _rdCompress) {
        if (_rdCompress) {
            // Initialize
            _rdStream = (z_stream *)calloc(1, sizeof(z_stream));
            _rdStream->zalloc = zlib_calloc;
            _rdStream->zfree = zlib_free;
            
            if (inflateInit(_rdStream) != Z_OK) {
                free(_rdStream);
                _rdStream = NULL;
                _rdCompress = NO;
                [[self world] outputStatus:@"Unable to initialize MCCP decompresser!" toSpawn:@""];
                [[self world] disconnectWithMessage:@"Disconnected due to compression protocol negotiation failure."];                
                return;
            }
            
            _rdCatchupTimer = [[NSTimer scheduledTimerWithTimeInterval:0.5 target:self selector:@selector(compressTimerFired:) userInfo:nil repeats:YES] retain];
            
            if (!_rdHoldoverBuffer)
                _rdHoldoverBuffer = [[NSMutableData data] retain];
        }
        else {
            // Disable
            [self endStream];
            [_rdCatchupTimer invalidate];
            [_rdCatchupTimer release];
            _rdCatchupTimer = nil;
            [_rdHoldoverBuffer release];
            _rdHoldoverBuffer = nil;               
        }
    }
}

- (void) addBytesToHoldover:(NSData *)dataBytes
{
    if (!_rdHoldoverBuffer)
        _rdHoldoverBuffer = [[NSMutableData data] retain];
        
    [_rdHoldoverBuffer appendData:dataBytes];
}

- (void) filterInput:(id) object
{
    if (_rdCompress && _rdStream && [object isKindOfClass:[NSMutableData class]]) {
        NSMutableData *mutableData = (NSMutableData *)object;
        [_rdHoldoverBuffer appendData:mutableData];
        [mutableData setLength:0];

        // #27: drain inflate through a fixed buffer until it has no more
        // output, rather than guessing the expanded size.
        unsigned char chunk[RD_INFLATE_CHUNK];
        const unsigned char *input = [_rdHoldoverBuffer bytes];
        NSUInteger inputLength = [_rdHoldoverBuffer length];
        NSUInteger consumed = 0;
        int status = Z_OK;

        while ((status == Z_OK) && (consumed < inputLength)) {
            // Both counts fit zlib's uInt fields.
            uInt slice = (uInt)MIN(inputLength - consumed, (NSUInteger)RD_INFLATE_MAX_INPUT);
            _rdStream->next_in = (Bytef *)(input + consumed);
            _rdStream->avail_in = slice;
            do {
                _rdStream->next_out = chunk;
                _rdStream->avail_out = RD_INFLATE_CHUNK;
                status = inflate(_rdStream, Z_SYNC_FLUSH);
                if ((status == Z_OK) || (status == Z_STREAM_END) || (status == Z_BUF_ERROR))
                    [mutableData appendBytes:chunk length:(RD_INFLATE_CHUNK - _rdStream->avail_out)];
            } while ((status == Z_OK) && (_rdStream->avail_out == 0));
            consumed += slice - _rdStream->avail_in;
            // Z_BUF_ERROR means inflate needs input it does not have yet.
            if (status == Z_BUF_ERROR)
                status = (_rdStream->avail_in == 0) ? Z_OK : Z_DATA_ERROR;
        }

        if ((status == Z_OK) || (status == Z_STREAM_END)) {
            [_rdHoldoverBuffer replaceBytesInRange:NSMakeRange(0,consumed) withBytes:NULL length:0];
            if (status == Z_STREAM_END) {
                // Anything after the end of the stream is uncompressed.
                [mutableData appendData:_rdHoldoverBuffer];
                [_rdHoldoverBuffer setLength:0];
                [[self world] compress:NO];
            }
        }
        else {
            [mutableData setLength:0];
            [[self world] outputStatus:@"MCCP decompression error!" toSpawn:@""];
            [[self world] disconnectWithMessage:@"Disconnected due to error in compressed stream."]; 
            [[self world] compress:NO];
        }
    }
}

@end
