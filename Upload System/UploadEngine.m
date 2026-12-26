//
//  UploadEngine.m
//  Atlantis
//
//  Created by Rachel Blackman on 5/20/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import "UploadEngine.h"
#import "RDAtlantisWorldInstance.h"

@implementation UploadEngine

// Files are read as UTF-8. A file with anything else in it is taken to be an
// older one in the default C string encoding, which every upload used before #60.
static NSStringEncoding RDUploadFileEncoding(NSString *filename)
{
    NSData *contents = [NSData dataWithContentsOfFile:filename options:NSDataReadingMappedIfSafe error:NULL];
    NSString *text = contents ? [[NSString alloc] initWithData:contents encoding:NSUTF8StringEncoding] : nil;
    NSStringEncoding encoding = text ? NSUTF8StringEncoding : [NSString defaultCStringEncoding];
    [text release];
    return encoding;
}

// The number of bytes at the end of a UTF-8 string that begin a character
// without finishing it.
static size_t RDUnfinishedUTF8Length(const char *bytes, size_t length)
{
    for (size_t count = 1; count <= 3 && count <= length; count++) {
        unsigned char byte = (unsigned char)bytes[length - count];
        if (byte < 0x80)
            return 0;
        if (byte >= 0xC0) {
            size_t needed = byte >= 0xF0 ? 4 : byte >= 0xE0 ? 3 : 2;
            return count < needed ? count : 0;
        }
    }
    return 0;
}

+ (NSString *) uploaderName
{
    return @"Base Uploader";
}

- (id) initWithFile:(NSString *) filename forWorld:(RDAtlantisWorldInstance *)world atInterval:(NSTimeInterval)timerLen withPrefix:(NSString *) prefix suffix:(NSString *) suffix;
{
    self = [super init];
    if (self) {
        // #127: the lines would be lost.
        if (![world isConnected]) {
            [world handleStatusOutput:[NSString stringWithFormat:@"Can't upload %@ because the world isn't connected.\n", filename]];
            [self release];
            return nil;
        }

        const char *path = [filename fileSystemRepresentation];
        _rdFile = path ? fopen(path, "r") : NULL;
        if (!_rdFile) {
            [self release];
            return nil;
        }

        _rdFileEncoding = RDUploadFileEncoding(filename);
        if (_rdFileEncoding == NSUTF8StringEncoding) {
            // Skip a byte order mark, which isn't part of the text.
            char mark[3];
            if (fread(mark, 1, 3, _rdFile) != 3 || memcmp(mark, "\xEF\xBB\xBF", 3) != 0)
                rewind(_rdFile);
        }

        if (prefix)
            _rdPrefix = [prefix retain];
        else
            _rdPrefix = [[NSString string] retain];
            
        if (suffix)
            _rdSuffix = [suffix retain];
        else
            _rdSuffix = [[NSString string] retain];

        _rdWorld = [world retain];
        [_rdWorld addUploader:self];
        
        _rdFilename = [filename retain];

        _rdTimer = [[NSTimer scheduledTimerWithTimeInterval:timerLen target:self selector:@selector(fireTimer) userInfo:nil repeats:YES] retain];    
    }
    return self;
}

- (void) dealloc
{
    [_rdTimer invalidate];
    if (_rdFile)
        fclose(_rdFile);
    [_rdPrefix release];
    [_rdSuffix release];
    [_rdWorld release];
    [_rdTimer release];
    [_rdFilename release];
    [super dealloc];
}

- (void) fireTimer
{

}

- (BOOL) readLine:(char *) buffer size:(int) size
{
    if (!fgets(buffer, size, _rdFile))
        return NO;

    if (_rdFileEncoding == NSUTF8StringEncoding) {
        size_t length = strlen(buffer);
        size_t unfinished = RDUnfinishedUTF8Length(buffer, length);
        if (unfinished && fseeko(_rdFile, -(off_t)unfinished, SEEK_CUR) == 0)
            buffer[length - unfinished] = '\0';
    }
    return YES;
}

- (NSString *) stringFromLine:(const char *) line
{
    NSString *string = [NSString stringWithCString:line encoding:_rdFileEncoding];
    // The file may have changed since its encoding was checked.
    if (!string)
        string = [NSString stringWithCString:line encoding:NSISOLatin1StringEncoding];
    return string ?: @"";
}

- (void) endUploadWithStatus:(NSString *) status
{
    if (!_rdFile)
        return;

    // Sending a line can disconnect the world, so the caller may be fireTimer.
    [[self retain] autorelease];
    [_rdTimer invalidate];
    FILE *file = _rdFile;
    _rdFile = NULL;
    fclose(file);
    [_rdWorld handleStatusOutput:status];
    [_rdWorld removeUploader:self];
}

- (void) finishUpload
{
    [self endUploadWithStatus:[NSString stringWithFormat:@"Finished uploading %@\n", _rdFilename]];
}

- (void) stopUpload
{
    [self endUploadWithStatus:[NSString stringWithFormat:@"Stopped uploading %@ because the world disconnected.\n", _rdFilename]];
}

- (RDAtlantisWorldInstance *) world
{
    return _rdWorld;
}

- (NSString *) prefix
{
    return _rdPrefix;
}

- (NSString *) suffix
{
    return _rdSuffix;
}

/* Template

- (id) initWithFile:(NSString *) filename forWorld:(RDAtlantisWorldInstance *)world atInterval:(NSTimeInterval)timerLen withPrefix:(NSString *) prefix suffix:(NSString *) suffix;
{
    self = [super initWithFile:filename forWorld:world atInterval:timerLen withPrefix:prefix suffix:suffix];
    if (self) {
        // Custom initialization
    }
    return self;
}

- (void) dealloc
{
    // Custom deallocation
    [super dealloc];
}

- (void) fireTimer
{

}

- (void) finishUpload
{
    [super finishUpload];
    // Close file, et al
}

*/

@end
