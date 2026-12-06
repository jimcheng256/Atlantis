// Stands in for Atlantis's call sites. Each method follows the shape of the
// Atlantis code named in its comment, and reaches the manager only through
// the RDNestedViewManaging protocols.

#import <Cocoa/Cocoa.h>
#import "RDNestedViewManaging.h"
#import "SpikeSpawn.h"

NS_ASSUME_NONNULL_BEGIN

NS_SWIFT_UI_ACTOR
@interface SpikeAtlantisClient : NSObject <RDNestedViewManagerDelegate>

/// Becomes the manager's delegate, as RDAtlantisMainController does, and
/// observes Lemuria's notifications.
- (instancetype)initWithManager:(id<RDNestedViewManaging>)manager NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;

@property (nonatomic, readonly, strong) id<RDNestedViewManaging> manager;

/// RDAtlantisSpawn's initializer: creates a spawn and adds it.
- (SpikeSpawn *)openSpawnAtPath:(NSString *)path;
/// Action-SpawnFocus: viewByPath: then selectView:.
- (BOOL)focusSpawnAtPath:(NSString *)path;
/// Action-CloseFocused: currentFocusedView then viewRequestedClose:.
- (BOOL)closeFocusedSpawn;
/// RDAtlantisWorldInstance closing a world: viewByUid: then removeView:.
- (BOOL)removeSpawnWithUID:(NSString *)uid;
/// RDAtlantisWorldInstance output: append, then view:hasActivity:YES.
- (void)sendLine:(NSString *)line toPath:(NSString *)path;
/// RDAtlantisApplication's Control-Tab: the key window's display's
/// nextView, then selectView:.
- (BOOL)selectNextSpawnInWindow:(NSWindow *)window;
/// RDAtlantisApplication's Command-digit: realViewsFlattened, then
/// selectView:. The number counts from 1.
- (BOOL)selectSpawnNumber:(NSUInteger)number inWindow:(NSWindow *)window;
/// RDAtlantisMainController's toggleSpawnListInWindow:, which
/// Action-ToggleSpawnList calls: expand or collapse the window's view list.
- (BOOL)toggleSpawnListInWindow:(NSWindow *)window;
/// ToolbarSearchController's Search and Clear, and RDLogOpener: the
/// window's own selected spawn, from its display's selectedView, rather
/// than currentFocusedView. Nil when the window has no display or its
/// selection is not a spawn.
- (nullable SpikeSpawn *)selectedSpawnInWindow:(NSWindow *)window;
/// RenameWindowPanel: windowForUID: then renameWindow:withTitle:.
- (BOOL)renameWindowWithUID:(NSString *)uid to:(nullable NSString *)title;
/// RenameWindowPanel's per-window sheet: the window's ID when the sheet
/// ends, then a rename only while windowForUID: still returns that window.
- (BOOL)renameWindow:(NSWindow *)window to:(nullable NSString *)title;
/// AtlantisState: the current window's ID for events and scripts.
- (nullable NSString *)currentWindowUID;
/// The Unseen Activity command.
- (BOOL)selectNextActiveSpawn;

/// Placeholder weights the delegate answers, by path.
@property (nonatomic, readonly, strong) NSMutableDictionary<NSString *, NSNumber *> *placeholderWeights;
/// Each notification received, as "new:<path>", "none:<path>", or
/// "selection:<path>".
@property (nonatomic, readonly, copy) NSArray<NSString *> *notificationLog;
/// Each toolbar request, as "<windowUID>|<currentWindowUID during the call>".
@property (nonatomic, readonly, copy) NSArray<NSString *> *toolbarRequests;

@end

NS_ASSUME_NONNULL_END
