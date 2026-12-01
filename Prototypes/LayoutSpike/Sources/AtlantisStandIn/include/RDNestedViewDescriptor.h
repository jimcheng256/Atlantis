// Shaped like Lemuria's RDNestedViewDescriptor, as RDAtlantisSpawn and
// WorldNotesView adopt it. The layout store owns the view tree, so the
// bridge never calls Lemuria's tree methods. They stay as optional methods
// so existing adopters compile unchanged.

#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

NS_SWIFT_UI_ACTOR
@protocol RDNestedViewDescriptor <NSObject>

- (NSString *)viewUID;
- (NSString *)viewPath;
- (NSString *)viewName;
- (NSUInteger)viewWeight;
- (nullable NSImage *)viewIcon;

/// The view's content. The bridge moves this same instance between windows.
- (NSView *)view;

- (void)viewWasFocused;
- (void)viewWasUnfocused;

/// Called once, after the view and its subtree leave every window.
- (void)close;

- (BOOL)isLive;
- (BOOL)isLiveSelf;
- (nullable NSString *)closeInfoString;

@optional
// Lemuria's own copy of the tree. Not called by the bridge.
- (BOOL)isFolder;
- (nullable NSArray *)subviewDescriptors;
- (BOOL)addSubview:(id<RDNestedViewDescriptor>)newView;
- (BOOL)removeSubview:(id<RDNestedViewDescriptor>)oldView;
- (void)sortSubviews;

@end

NS_ASSUME_NONNULL_END
