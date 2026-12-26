//
//  UploadEngine.h
//  Atlantis
//
//  Created by Rachel Blackman on 5/20/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import <Cocoa/Cocoa.h>

@class RDAtlantisWorldInstance;

@interface UploadEngine : NSObject {

    FILE                    *_rdFile;
    NSStringEncoding         _rdFileEncoding;
    NSTimer                 *_rdTimer;
    NSString                *_rdPrefix;
    NSString                *_rdSuffix;
    
    NSString                *_rdFilename;
    
    RDAtlantisWorldInstance *_rdWorld;

}

+ (NSString *) uploaderName;

- (id) initWithFile:(NSString *) filename forWorld:(RDAtlantisWorldInstance *)world atInterval:(NSTimeInterval)timerLen withPrefix:(NSString *) prefix suffix:(NSString *) suffix;
- (void) fireTimer;
- (void) finishUpload;
- (void) stopUpload; // The world disconnected before the end of the file.

// Reads a line as fgets does, without ending in the middle of a character.
- (BOOL) readLine:(char *) buffer size:(int) size;
- (NSString *) stringFromLine:(const char *) line;

- (RDAtlantisWorldInstance *) world;
- (NSString *) prefix;
- (NSString *) suffix;


@end
