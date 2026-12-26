#import "../Core/AtlantisProfile.h"
//
//  WorldCollection.m
//  Atlantis
//
//  Created by Rachel Blackman on 3/12/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import "WorldCollection.h"
#import "RDAtlantisWorldPreferences.h"
#import "RDAtlantisMainController.h"
#import "RDAtlantisWorldInstance.h"
#import <Lemuria/Lemuria.h>
#import "NSDictionary+XMLPersistence.h"

NSInteger compareWorlds(id obj1, id obj2, void *context)
{
    RDAtlantisWorldPreferences *prefs1 = (RDAtlantisWorldPreferences *)obj1;
    RDAtlantisWorldPreferences *prefs2 = (RDAtlantisWorldPreferences *)obj2;
    
    NSString *name1 = [prefs1 preferenceForKey:@"atlantis.world.name" withCharacter:nil];
    NSString *name2 = [prefs2 preferenceForKey:@"atlantis.world.name" withCharacter:nil];

    if (name1 && name2)
        return [name1 compare:name2];
    else
        return NSOrderedSame;
}

@implementation WorldCollection

- (id) init
{
    return [self initWithWorldDirectory:RDAtlantisStoragePath(@"worlds")];
}

- (instancetype)initWithWorldDirectory:(NSString *)directory
{
    self = [super init];
    if (self) {
        _rdWorlds = [[NSMutableArray alloc] init];
        _worldDirectory = [directory copy];
    }
    return self;
}

- (void) dealloc
{
    [_worldDirectory release];
    [_rdWorlds release];
    [super dealloc];
}

- (NSArray *) worlds
{
    return _rdWorlds;
}

- (NSUInteger) count
{
    return [_rdWorlds count];
}

- (void) sortWorlds
{
    [_rdWorlds sortUsingFunction:compareWorlds context:nil];
}

- (RDAtlantisWorldPreferences *) worldForName:(NSString *) worldName
{
    NSEnumerator *worldEnum = [_rdWorlds objectEnumerator];
    RDAtlantisWorldPreferences *result = nil;
    RDAtlantisWorldPreferences *walk;
    
    while (!result && (walk = [worldEnum nextObject])) {
        NSString *tempWorldName = 
            [walk preferenceForKey:@"atlantis.world.name" withCharacter:nil fallback:NO];
            
        if (tempWorldName && [tempWorldName isEqualToString:worldName])
            result = walk;
    }
    
    return walk;
}

- (RDAtlantisWorldPreferences *) worldForUUID:(NSString *) worldName
{
    NSEnumerator *worldEnum = [_rdWorlds objectEnumerator];
    RDAtlantisWorldPreferences *result = nil;
    RDAtlantisWorldPreferences *walk;
    
    while (!result && (walk = [worldEnum nextObject])) {
        NSString *tempWorldName = 
            [walk uuid];
            
        if (tempWorldName && [tempWorldName isEqualToString:worldName])
            result = walk;
    }
    
    return walk;
}


- (BOOL) createDirectoriesToFile:(NSString *) filename
{
    NSArray *pathComponents = [[[filename stringByExpandingTildeInPath] stringByDeletingLastPathComponent] pathComponents];
    
    NSString *currentPath = @"";
    NSFileManager *fileman = [NSFileManager defaultManager];
    BOOL isDirectory;
    
    NSEnumerator *pathEnum = [pathComponents objectEnumerator];
    NSString *pathFragment = @"/";
    
    do {
        currentPath = [currentPath stringByAppendingPathComponent:pathFragment];
        if ([fileman fileExistsAtPath:currentPath isDirectory:&isDirectory]) {
            if (!isDirectory)
                return NO;
        }
        else {
            if (![fileman createDirectoryAtPath:currentPath withIntermediateDirectories:NO attributes:nil error:NULL])
                return NO;
        }
    } while (pathFragment = [pathEnum nextObject]);

    return YES;
}

- (void) saveAllWorlds
{
    NSEnumerator *worldEnum = [_rdWorlds objectEnumerator];

    RDAtlantisWorldPreferences *prefWalk;
    
    while (prefWalk = [worldEnum nextObject]) {
        NSString *worldName = 
            [prefWalk uuid];
        BOOL expiring = [prefWalk expiring];
    
        if (worldName && !expiring) {
            NSString *filename = 
                [_worldDirectory stringByAppendingPathComponent:[worldName stringByAppendingPathExtension:@"awd"]];
                    
            filename = [filename stringByExpandingTildeInPath];
            [self createDirectoriesToFile:filename];

            RDAtlantisWriteArchive(prefWalk, filename);
        }
    }
}

- (void) saveDirtyWorlds
{
    NSEnumerator *worldEnum = [_rdWorlds objectEnumerator];

    RDAtlantisWorldPreferences *prefWalk;
    
    while (prefWalk = [worldEnum nextObject]) {
        NSString *worldName = 
            [prefWalk uuid];
        BOOL expiring = [prefWalk expiring];
        BOOL dirty = [prefWalk dirty];
    
        if (worldName && !expiring && dirty) {
            NSString *filename = 
                [_worldDirectory stringByAppendingPathComponent:[worldName stringByAppendingPathExtension:@"awd"]];
                    
            filename = [filename stringByExpandingTildeInPath];
            [self createDirectoriesToFile:filename];

            RDAtlantisWriteArchive(prefWalk, filename);
        }
    }
}


- (void) saveWorld:(RDAtlantisWorldPreferences *)world
{
    NSString *worldName = 
        [world uuid];

    BOOL temporary = [[world preferenceForKey:@"atlantis.world.temporary" withCharacter:nil] boolValue];    
    BOOL expiring = [world expiring];

    if (worldName && !temporary && !expiring) {
        NSString *filename = 
            [_worldDirectory stringByAppendingPathComponent:[worldName stringByAppendingPathExtension:@"awd"]];
                
        filename = [filename stringByExpandingTildeInPath];
        [self createDirectoriesToFile:filename];
        
        RDAtlantisWriteArchive(world, filename);
    }
}

- (void) addDefaultWorlds
{
    RDAtlantisWorldPreferences *tempPref;
    
    // OGR
    tempPref = [[RDAtlantisWorldPreferences alloc] init];
    [tempPref setPreference:@"Gateway" forKey:@"atlantis.world.name" withCharacter:nil];
    [tempPref setPreference:@"connect.mu-gateway.net" forKey:@"atlantis.world.host" withCharacter:nil];
    [tempPref setPreference:[NSNumber numberWithInt:6700] forKey:@"atlantis.world.port" withCharacter:nil];
    [tempPref setPreference:@"OGR" forKey:@"atlantis.world.displayName" withCharacter:nil];
    [tempPref setPreference:@"http://www.mu-gateway.net/" forKey:@"atlantis.world.website" withCharacter:nil];
    [tempPref setPreference:@"GATEWAY is a server set up specifically to provide resources to the MUSH/MUX community.  You can find advertisements for games, help with coding, recruit players, or even try to find staff for your budding game there." forKey:@"atlantis.world.description" withCharacter:nil];
    [tempPref addCharacter:@"Guest"];
    [tempPref setPreference:@"Guest" forKey:@"atlantis.world.character" withCharacter:@"Guest"];
    [tempPref setPreference:@"guest" forKey:@"atlantis.world.password" withCharacter:@"Guest"];
    [_rdWorlds addObject:tempPref];
    [tempPref release];

    // Arx
    tempPref = [[RDAtlantisWorldPreferences alloc] init];
    [tempPref setPreference:@"Arx" forKey:@"atlantis.world.name" withCharacter:nil];
    [tempPref setPreference:@"play.arxgame.org" forKey:@"atlantis.world.host" withCharacter:nil];
    [tempPref setPreference:[NSNumber numberWithInt:3000] forKey:@"atlantis.world.port" withCharacter:nil];
    [tempPref setPreference:@"http://play.arxgame.org/" forKey:@"atlantis.world.website" withCharacter:nil];
    [_rdWorlds addObject:tempPref];
    [tempPref release];
    
}

- (void) loadAllWorlds
{
    [self loadWorldsReturningRejectedArchivePaths];
}

- (NSArray<NSString *> *)loadWorldsReturningRejectedArchivePaths
{
    NSString *worldPath = _worldDirectory;
    NSMutableArray<NSString *> *rejectedPaths = [NSMutableArray array];

    NSDirectoryEnumerator *dirEnum = [[NSFileManager defaultManager] enumeratorAtPath:worldPath];
    NSString *filename;
    
    while (filename = [dirEnum nextObject]) {
        if ([[filename pathExtension] isEqualToString:@"awd"]) {
            NSString *fullPath = [NSString stringWithFormat:@"%@/%@", worldPath, filename];
            
            NSData *data = [NSData dataWithContentsOfFile:fullPath];
            NSKeyedUnarchiver *decoder = nil;
            @try {
                if (data) {
                    decoder = [[NSKeyedUnarchiver alloc] initForReadingFromData:data error:NULL];
                    // Existing world archives contain classes that implement NSCoding.
                    [decoder setRequiresSecureCoding:NO];
                    [decoder setDecodingFailurePolicy:NSDecodingFailurePolicySetErrorAndReturn];
                    id root = [decoder decodeObjectForKey:NSKeyedArchiveRootObjectKey];
                    [decoder finishDecoding];
                    if (![decoder error] && [root isKindOfClass:[RDAtlantisWorldPreferences class]]) {
                        [_rdWorlds addObject:root];
                        continue;
                    }
                }
            } @catch (NSException *exception) {
                NSLog(@"Could not decode world archive %@: %@", fullPath, [exception reason]);
            } @finally {
                [decoder release];
            }
            [rejectedPaths addObject:fullPath];
        }
    }
    [self sortWorlds];
    if ([self count] == 0) {
        [self addDefaultWorlds];
    }
    return [rejectedPaths sortedArrayUsingSelector:@selector(compare:)];
}

- (void) doAutoconnects
{
    NSEnumerator *worldEnum = [_rdWorlds objectEnumerator];
    RDAtlantisWorldPreferences *newPrefs;
    
    while (newPrefs = [worldEnum nextObject]) {
        BOOL instance = NO;
        BOOL connect = NO;
        
        NSNumber *tempNumber = [newPrefs preferenceForKey:@"atlantis.world.autoconnect" withCharacter:nil fallback:NO];
        if ([tempNumber boolValue]) {
            instance = YES;
            connect = YES;
        }
        tempNumber = [newPrefs preferenceForKey:@"atlantis.world.autoopen" withCharacter:nil fallback:NO];                
        if (!instance && [tempNumber boolValue]) {
            instance = YES;
        }
        
        if (instance) {
            RDAtlantisWorldInstance *instance =                        
            [[RDAtlantisWorldInstance alloc] initWithWorld:newPrefs forCharacter:nil withBasePath:[newPrefs basePathForCharacter:nil]];
            
            if (connect)
                [instance connect];
            else
                [instance outputStatus:@"World was auto-opened, but not connected." toSpawn:@""];
        }
        
        
        NSEnumerator *charEnum = [[newPrefs characters] objectEnumerator];
        NSString *charWalk;
        
        while (charWalk = [charEnum nextObject]) {
            instance = NO;
            connect = NO;
            
            tempNumber = [newPrefs preferenceForKey:@"atlantis.world.autoconnect" withCharacter:charWalk fallback:NO];
            if ([tempNumber boolValue]) {
                instance = YES;
                connect = YES;
            }
            
            tempNumber = [newPrefs preferenceForKey:@"atlantis.world.autoopen" withCharacter:charWalk fallback:NO];
            if (!instance && [tempNumber boolValue]) {
                instance = YES;
            }
            
            if (instance) {
                RDAtlantisWorldInstance *charInstance =                        
                [[RDAtlantisWorldInstance alloc] initWithWorld:newPrefs forCharacter:charWalk withBasePath:[newPrefs basePathForCharacter:charWalk]];
                
                if (connect)
                    [charInstance connect];
                else
                    [charInstance outputStatus:@"World was auto-opened, but not connected." toSpawn:@""];
                
            }                    
        }
    }
}

- (void) deleteFileForWorld:(RDAtlantisWorldPreferences *)world
{
    NSString *worldName = 
        [world uuid];
    
    if (worldName) {
        NSString *filename = 
        [_worldDirectory stringByAppendingPathComponent:[worldName stringByAppendingPathExtension:@"awd"]];
        
        filename = [filename stringByExpandingTildeInPath];
        [[NSFileManager defaultManager] removeItemAtPath:filename error:NULL];
    }
}

- (void) addWorld:(RDAtlantisWorldPreferences *)world
{
    if (![_rdWorlds containsObject:world]) {
        [_rdWorlds addObject:world];
        [self sortWorlds];
    }
}

- (void) removeWorld:(RDAtlantisWorldPreferences *)world
{
    if ([_rdWorlds containsObject:world]) {
        // #120: an open session still saves its world when it closes.
        [world expire];
        [self deleteFileForWorld:world];
        [_rdWorlds removeObject:world];
    }
}

- (void) connectWorldFromMenu:(id) sender
{
    NSMenuItem *item = (NSMenuItem *)sender;
    NSString *characterName = nil;
    
    RDAtlantisWorldPreferences *world = [item representedObject];
    if ([item indentationLevel] == 1) {
        characterName = [item title];
    }

    RDAtlantisWorldInstance *instance;
    NSString *path = [world basePathForCharacter:characterName];
    
    instance = [[RDAtlantisMainController controller] connectedWorld:path];
    if (!instance) {
        instance = [[RDAtlantisWorldInstance alloc] initWithWorld:world forCharacter:characterName withBasePath:[world basePathForCharacter:characterName]];
    }
    else if ([RDAtlantisDefaults() boolForKey:@"atlantis.worldMenu.doubleConnect"]) {
        NSString *basePath = [world basePathForCharacter:characterName];
        NSString *result;
        
        BOOL done = NO;
        int counter = 2;
        
        while (!done) {
            result = [NSString stringWithFormat:@"%@ (%d)", basePath, counter];
            if ([[RDAtlantisMainController controller] connectedWorld:result]) {
                counter++;
            }
            else {
                done = YES;
            }
        }
        
        instance = [[RDAtlantisWorldInstance alloc] initWithWorld:world forCharacter:characterName withBasePath:result];
    }
    
    if (![instance isConnecting]) {
        [instance connect];
    }
        
    id <RDNestedViewDescriptor> view = [[RDNestedViewManager manager] viewByPath:path];
    if (view) {
        [[RDNestedViewManager manager] selectView:view];
    }
}

- (NSMenu *) worldMenu
{
    NSMenu *worlds = [NSMenu new];
    [worlds setAutoenablesItems:NO];
    
    NSMenuItem *addressItem = [[NSMenuItem alloc] initWithTitle:@"Open Address Book..." action:@selector(addressBook:) keyEquivalent:@""];
    [addressItem setTarget:[RDAtlantisMainController controller]];
    [worlds addItem:addressItem];
    [addressItem release];
    
    [worlds addItem:[NSMenuItem separatorItem]];
    
    NSEnumerator *worldEnum = [_rdWorlds objectEnumerator];
    RDAtlantisWorldPreferences *worldWalk;
    RDAtlantisMainController *controller = [RDAtlantisMainController controller];
    
    while (worldWalk = [worldEnum nextObject]) {
        NSString *worldName = [worldWalk preferenceForKey:@"atlantis.world.name" withCharacter:nil];
        NSString *worldPath = [worldWalk basePathForCharacter:nil];

        // A world saved before it was named has no title; NSMenuItem rejects nil.
        if (![worldName length])
            worldName = @"Untitled World";

        NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:worldName action:@selector(connectWorldFromMenu:) keyEquivalent:@""];
        [item setTarget:self];
        [item setRepresentedObject:worldWalk];
        
        RDAtlantisWorldInstance *instance = [controller connectedWorld:worldPath];
        BOOL connected = NO;
        if (instance)
            connected = [instance isConnecting];
        
        if (![RDAtlantisDefaults() boolForKey:@"atlantis.worldMenu.doubleConnect"])
            [item setEnabled:!connected];

        [worlds addItem:item];
        [item release];
        
        NSEnumerator *charEnum = [[worldWalk characters] objectEnumerator];
        NSString *charWalk;
        
        while (charWalk = [charEnum nextObject]) {
            item = [[NSMenuItem alloc] initWithTitle:charWalk action:@selector(connectWorldFromMenu:) keyEquivalent:@""];
            [item setTarget:self];
            [item setRepresentedObject:worldWalk];
            [item setIndentationLevel:1];

            instance = [controller connectedWorld:[worldWalk basePathForCharacter:charWalk]];
            connected = NO;
            if (instance)
                connected = [instance isConnecting];
        
            if (![RDAtlantisDefaults() boolForKey:@"atlantis.worldMenu.doubleConnect"])
                [item setEnabled:!connected];
        
            [worlds addItem:item];
            [item release];
        }
    }
    
    return worlds;
}

- (RDAtlantisWorldPreferences *) importWorldXML:(NSString *)filename
{
    return [self importWorldXML:filename storageError:NULL];
}

- (RDAtlantisWorldPreferences *) importWorldXML:(NSString *)filename storageError:(NSError **)error
{
    if (error)
        *error = nil;
    NSDictionary *tempWorldValues = [NSDictionary dictionaryWithContentsOfXMLFile:filename];

    if (tempWorldValues) {
        NSDictionary *world = [tempWorldValues objectForKey:@"world"];
        if (!world) {
            id temp = [[tempWorldValues allValues] firstObject];
            if ([temp isKindOfClass:[NSDictionary class]]) {
                world = [temp objectForKey:@"world"];
            }
        }
        if ([world isKindOfClass:[NSDictionary class]]) {
            NSString *basename = [world objectForKey:@"name"];

            if (![basename isKindOfClass:[NSString class]])
                return nil;
            NSString *name = basename;
            int loop = 1;

            while ([self worldForName:name]) {
                name = [NSString stringWithFormat:@"%@-%d", basename, loop];
                loop++;
            }

            NSString *host = [world objectForKey:@"host"];
            NSString *port = [world objectForKey:@"port"];
            NSString *url = [world objectForKey:@"url"];

            NSString *serverType = [world objectForKey:@"linetype"];
            NSDictionary *guestchar = [world objectForKey:@"guest"];
            if (![host isKindOfClass:[NSString class]] || ![port isKindOfClass:[NSString class]] ||
                (url && ![url isKindOfClass:[NSString class]]) ||
                (serverType && ![serverType isKindOfClass:[NSString class]]) ||
                (guestchar && ![guestchar isKindOfClass:[NSDictionary class]]))
                return nil;

            NSString *character = [guestchar objectForKey:@"character"];
            NSString *pass = [guestchar objectForKey:@"password"];
            if ((character && ![character isKindOfClass:[NSString class]]) ||
                (pass && ![pass isKindOfClass:[NSString class]]))
                return nil;

            RDAtlantisWorldPreferences *newPrefs = [[RDAtlantisWorldPreferences alloc] init];
            [newPrefs setPreference:name forKey:@"atlantis.world.name" withCharacter:nil];
            [newPrefs setPreference:host forKey:@"atlantis.world.host" withCharacter:nil];
            [newPrefs setPreference:[NSNumber numberWithInt:[port intValue]] forKey:@"atlantis.world.port" withCharacter:nil];

            if (url) {
                [newPrefs setPreference:url forKey:@"atlantis.world.website" withCharacter:nil];
            }

            if (serverType && [[serverType lowercaseString] isEqualToString:@"mud"]) {
                [newPrefs setPreference:[NSNumber numberWithInt:AtlantisServerMud] forKey:@"atlantis.world.codebase" withCharacter:nil];
            }
            else if (serverType && [[serverType lowercaseString] isEqualToString:@"ire"]) {
                [newPrefs setPreference:[NSNumber numberWithInt:AtlantisServerIRE] forKey:@"atlantis.world.codebase" withCharacter:nil];
            }

            if (character && pass) {
                [newPrefs addCharacter:@"Guest"];
                [newPrefs setPreference:character forKey:@"atlantis.world.character" withCharacter:@"Guest"];
                [newPrefs setPreference:pass forKey:@"atlantis.world.password" withCharacter:@"Guest"];
            }

            NSString *archive = [[_worldDirectory stringByAppendingPathComponent:
                [[newPrefs uuid] stringByAppendingPathExtension:@"awd"]] stringByExpandingTildeInPath];
            NSString *directory = [archive stringByDeletingLastPathComponent];
            NSError *storageError = nil;
            NSData *data = [NSKeyedArchiver archivedDataWithRootObject:newPrefs
                requiringSecureCoding:NO error:&storageError];
            if (!data || ![[NSFileManager defaultManager] createDirectoryAtPath:directory
                    withIntermediateDirectories:YES attributes:nil error:&storageError] ||
                ![data writeToFile:archive options:NSDataWritingAtomic error:&storageError]) {
                if (error)
                    *error = storageError;
                [newPrefs release];
                return nil;
            }

            [self addWorld:newPrefs];
            [newPrefs autorelease];
            return newPrefs;
        }
    }

    // Unable to load file, display alert somehow?

    return nil;
}

@end
