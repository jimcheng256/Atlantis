// The part of Lemuria's RDNestedViewManager that Atlantis calls, as an
// Objective-C protocol the Swift bridge adopts. Atlantis reaches the manager
// with [RDNestedViewManager manager]; here the client is handed an object
// that conforms, because this target does not import Swift.
//
// Changed from Lemuria: windows are plain NSWindows. Where Atlantis checked
// [window isKindOfClass:[RDNestedViewWindow class]] and used
// [window displayView], it asks the manager with -windowUIDForWindow: and
// -displayForWindow:.

#import <Cocoa/Cocoa.h>
#import "RDNestedViewDescriptor.h"

NS_ASSUME_NONNULL_BEGIN

/// Posted with the view as the object when a view gets its first unseen
/// activity.
extern NSNotificationName const RDLemuriaHasNewActivityNotification;
/// Posted with the view as the object when a view's activity is cleared.
extern NSNotificationName const RDLemuriaHasNoActivityNotification;
/// Posted with the view as the object when a view gains focus.
extern NSNotificationName const RDLemuriaViewSelectionDidChange;

NS_SWIFT_UI_ACTOR
@protocol RDNestedViewManagerDelegate <NSObject>
@optional
/// The weight of a path that has no open view, for placeholders.
- (NSUInteger)weightForView:(NSString *)path;
/// The toolbar for a new window, with the window ID as its identifier.
- (nullable NSToolbar *)nestedWindowToolbar:(NSString *)windowUID;
@end

/// What Atlantis uses of Lemuria's RDNestedViewDisplay, for one window.
NS_SWIFT_UI_ACTOR
@protocol RDNestedViewDisplaying <NSObject>
- (nullable id<RDNestedViewDescriptor>)selectedView;
/// The view Next View would select, without selecting it.
- (nullable id<RDNestedViewDescriptor>)nextView;
- (nullable id<RDNestedViewDescriptor>)previousView;
- (BOOL)isViewListCollapsed;
- (void)expandViewList;
- (void)collapseViewList;
/// Replaces [[display collection] realViewsFlattened]: the window's views
/// in display order.
- (NSArray<id<RDNestedViewDescriptor>> *)realViewsFlattened;
@end

NS_SWIFT_UI_ACTOR
@protocol RDNestedViewManaging <NSObject>

@property (nonatomic, weak, nullable) id<RDNestedViewManagerDelegate> delegate;

- (void)addView:(id<RDNestedViewDescriptor>)view;
/// Closes the view and its subtree at once, without asking.
- (void)removeView:(id<RDNestedViewDescriptor>)view;
/// Closes the view, asking first when it is live.
- (void)viewRequestedClose:(id<RDNestedViewDescriptor>)view;

- (void)selectView:(id<RDNestedViewDescriptor>)view;
- (BOOL)selectNextActiveView;
- (nullable id<RDNestedViewDescriptor>)currentFocusedView;
- (nullable id<RDNestedViewDescriptor>)viewByPath:(NSString *)path;
- (nullable id<RDNestedViewDescriptor>)viewByUid:(NSString *)uid;

- (void)view:(id<RDNestedViewDescriptor>)view hasActivity:(BOOL)activity;
- (BOOL)hasActivitySelf:(id<RDNestedViewDescriptor>)view;
- (NSArray<id<RDNestedViewDescriptor>> *)activeViews;

/// The main window's ID, or the ID of the window being created while its
/// toolbar is requested.
- (nullable NSString *)currentWindowUID;
- (nullable NSWindow *)windowForUID:(NSString *)windowUID;
- (void)renameWindow:(NSWindow *)window withTitle:(nullable NSString *)title;

- (nullable NSString *)windowUIDForWindow:(nullable NSWindow *)window;
- (nullable id<RDNestedViewDisplaying>)displayForWindow:(nullable NSWindow *)window;

@end

NS_ASSUME_NONNULL_END
