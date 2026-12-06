#import "SpikeAtlantisClient.h"

@implementation SpikeAtlantisClient {
    NSMutableArray<NSString *> *_notificationLog;
    NSMutableArray<NSString *> *_toolbarRequests;
    /// The spawns this client opened. Lemuria's notifications go through the
    /// default center, so in a process with other managers, such as parallel
    /// tests, the client logs only its own spawns.
    NSHashTable<SpikeSpawn *> *_spawns;
}

- (instancetype)initWithManager:(id<RDNestedViewManaging>)manager {
    self = [super init];
    if (self) {
        _manager = manager;
        _placeholderWeights = [NSMutableDictionary dictionary];
        _notificationLog = [NSMutableArray array];
        _toolbarRequests = [NSMutableArray array];
        _spawns = [NSHashTable weakObjectsHashTable];
        manager.delegate = self;

        NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
        [center addObserver:self selector:@selector(newActivity:) name:RDLemuriaHasNewActivityNotification object:nil];
        [center addObserver:self selector:@selector(noActivity:) name:RDLemuriaHasNoActivityNotification object:nil];
        [center addObserver:self selector:@selector(selectionChanged:) name:RDLemuriaViewSelectionDidChange object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (NSArray<NSString *> *)notificationLog {
    return [_notificationLog copy];
}

- (NSArray<NSString *> *)toolbarRequests {
    return [_toolbarRequests copy];
}

#pragma mark Call sites

- (SpikeSpawn *)openSpawnAtPath:(NSString *)path {
    SpikeSpawn *spawn = [[SpikeSpawn alloc] initWithPath:path];
    [_spawns addObject:spawn];
    [_manager addView:spawn];
    return spawn;
}

- (BOOL)focusSpawnAtPath:(NSString *)path {
    id<RDNestedViewDescriptor> view = [_manager viewByPath:path];
    if (!view)
        return NO;
    [_manager selectView:view];
    return YES;
}

- (BOOL)closeFocusedSpawn {
    id<RDNestedViewDescriptor> view = [_manager currentFocusedView];
    if (!view)
        return NO;
    [_manager viewRequestedClose:view];
    return YES;
}

- (BOOL)removeSpawnWithUID:(NSString *)uid {
    id<RDNestedViewDescriptor> view = [_manager viewByUid:uid];
    if (!view)
        return NO;
    [_manager removeView:view];
    return YES;
}

- (void)sendLine:(NSString *)line toPath:(NSString *)path {
    id<RDNestedViewDescriptor> view = [_manager viewByPath:path];
    if ([(NSObject *)view isKindOfClass:[SpikeSpawn class]]) {
        [((SpikeSpawn *)view).spawnView appendLine:line];
        [_manager view:view hasActivity:YES];
    }
}

- (BOOL)selectNextSpawnInWindow:(NSWindow *)window {
    id<RDNestedViewDisplaying> display = [_manager displayForWindow:window];
    id<RDNestedViewDescriptor> next = [display nextView];
    if (!next)
        return NO;
    [_manager selectView:next];
    return YES;
}

- (BOOL)selectSpawnNumber:(NSUInteger)number inWindow:(NSWindow *)window {
    NSArray<id<RDNestedViewDescriptor>> *views = [[_manager displayForWindow:window] realViewsFlattened];
    if (number == 0 || views.count < number)
        return NO;
    [_manager selectView:views[number - 1]];
    return YES;
}

- (BOOL)toggleSpawnListInWindow:(NSWindow *)window {
    id<RDNestedViewDisplaying> display = [_manager displayForWindow:window];
    if (!display)
        return NO;
    if ([display isViewListCollapsed])
        [display expandViewList];
    else
        [display collapseViewList];
    return YES;
}

- (SpikeSpawn *)selectedSpawnInWindow:(NSWindow *)window {
    id<RDNestedViewDescriptor> view = [[_manager displayForWindow:window] selectedView];
    if (![(NSObject *)view isKindOfClass:[SpikeSpawn class]])
        return nil;
    return (SpikeSpawn *)view;
}

- (BOOL)renameWindowWithUID:(NSString *)uid to:(NSString *)title {
    NSWindow *window = [_manager windowForUID:uid];
    if (!window)
        return NO;
    [_manager renameWindow:window withTitle:title];
    return YES;
}

- (BOOL)renameWindow:(NSWindow *)window to:(NSString *)title {
    NSString *uid = [_manager windowUIDForWindow:window];
    if (!uid || [_manager windowForUID:uid] != window)
        return NO;
    [_manager renameWindow:window withTitle:title];
    return YES;
}

- (NSString *)currentWindowUID {
    return [_manager currentWindowUID];
}

- (BOOL)selectNextActiveSpawn {
    return [_manager selectNextActiveView];
}

#pragma mark Delegate

- (NSUInteger)weightForView:(NSString *)path {
    return _placeholderWeights[path].unsignedIntegerValue;
}

- (NSToolbar *)nestedWindowToolbar:(NSString *)windowUID {
    NSString *current = [_manager currentWindowUID] ?: @"nil";
    [_toolbarRequests addObject:[NSString stringWithFormat:@"%@|%@", windowUID, current]];
    // As RDAtlantisMainController does, without autosaving the configuration.
    return [[NSToolbar alloc] initWithIdentifier:windowUID];
}

#pragma mark Notifications

- (void)log:(NSString *)kind notification:(NSNotification *)notification {
    id<RDNestedViewDescriptor> view = notification.object;
    if (![_spawns containsObject:view])
        return;
    [_notificationLog addObject:[NSString stringWithFormat:@"%@:%@", kind, [view viewPath]]];
}

- (void)newActivity:(NSNotification *)notification {
    [self log:@"new" notification:notification];
}

- (void)noActivity:(NSNotification *)notification {
    [self log:@"none" notification:notification];
}

- (void)selectionChanged:(NSNotification *)notification {
    [self log:@"selection" notification:notification];
}

@end
