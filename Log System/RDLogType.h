//
//  RDLogType.h
//  Atlantis
//
//  Created by Rachel Blackman on 2/14/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import <Cocoa/Cocoa.h>
#import "RDAtlantisWorldInstance.h"

@class AtlantisState;

typedef NS_ENUM(NSInteger, RDLogSaveMode) {
    RDLogSaveModeCreate,
    RDLogSaveModeAppend,
    RDLogSaveModeReplace,
};

@interface RDLogType : NSObject {

    NSString                    *_rdFilename;
    NSString                    *_rdSpawnPath;
    RDAtlantisWorldInstance     *_rdWorld;
    NSDictionary                *_rdOptions;
    NSFileHandle                *_rdLogfile;
    
    BOOL                         _rdTimestamps;

}

+ (NSString *) logtypeName;
+ (BOOL) canAppendToLog;
+ (BOOL) supportsOptions;

- (NSDictionary *) configureOptions:(NSDictionary *)oldOptions;

+ (NSString *) shortTypeName;
- (NSString *) shortTypeName;

- (id) initWithFilename:(NSString *)filename forSpawn:(NSString *)spawnPath inWorld:(RDAtlantisWorldInstance *)world;
- (id) initWithFilename:(NSString *)filename forSpawn:(NSString *)spawnPath inWorld:(RDAtlantisWorldInstance *)world withOptions:(NSDictionary *)dictionary;

- (BOOL) openFile;
- (BOOL)openFileForSavePanelWithMode:(RDLogSaveMode)mode
                     existingFile:(NSDictionary *)existingFile
                            error:(NSError **)error;
- (BOOL)openFileForSavePanelWithMode:(RDLogSaveMode)mode
                     existingFile:(NSDictionary *)existingFile
                  exportScrollback:(BOOL (^)(void))exportScrollback
                            error:(NSError **)error;
- (BOOL) closeFile;
- (BOOL) isOpen;

// Format-specific preparation that must wait until a staged export succeeds.
- (BOOL)isPreparingSavePanelFile;
- (BOOL)prepareLogCompanionFiles;

- (NSString *) filename;
- (NSString *) spawnPath;
- (NSFileHandle *) fileHandle;
- (RDAtlantisWorldInstance *) world;
- (NSDictionary *) options;

- (NSDictionary *) defaultOptions;

- (BOOL) writeTimestamps;
- (void) setWriteTimestamps:(BOOL) timestamps;
- (NSString *)timeStringForLogTimestamp:(NSDate *)timestamp;

- (void) writeStringToFile:(NSString *)string;

- (BOOL) shouldWriteForState:(AtlantisState *)state;
- (void) writeString:(NSAttributedString *)string withState:(AtlantisState *)state;

@end
