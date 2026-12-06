//
//  WorldCollection.h
//  Atlantis
//
//  Created by Rachel Blackman on 3/12/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import <Cocoa/Cocoa.h>
@class RDAtlantisWorldPreferences;

@interface WorldCollection : NSObject {

    NSMutableArray              *_rdWorlds;
    NSString                    *_worldDirectory;

}

- (instancetype)initWithWorldDirectory:(NSString *)directory;
- (NSArray *) worlds;
- (NSUInteger) count;

- (void) addWorld:(RDAtlantisWorldPreferences *) world;
- (void) removeWorld:(RDAtlantisWorldPreferences *) world;
- (RDAtlantisWorldPreferences *) worldForName:(NSString *) name;
- (RDAtlantisWorldPreferences *) worldForUUID:(NSString *) uuid;

- (void) loadAllWorlds;
- (NSArray<NSString *> *)loadWorldsReturningRejectedArchivePaths;
- (void) saveAllWorlds;
- (void) saveDirtyWorlds;
- (void) saveWorld:(RDAtlantisWorldPreferences *)world;

- (void) doAutoconnects;

- (RDAtlantisWorldPreferences *) importWorldXML:(NSString *)filename;
- (RDAtlantisWorldPreferences *) importWorldXML:(NSString *)filename storageError:(NSError **)error;

- (NSMenu *) worldMenu;

@end
