// A minimal stand-in for RDAtlantisSpawn: a view descriptor whose content is
// an NSView subclass that holds its own state.

#import <Cocoa/Cocoa.h>
#import "RDNestedViewDescriptor.h"

NS_ASSUME_NONNULL_BEGIN

/// The spawn's content. Its state lives in the view instance, so a move
/// that recreated or reset the view would show up as changed state.
NS_SWIFT_UI_ACTOR
@interface SpikeSpawnView : NSView

/// Unique to this instance, set once at creation.
@property (nonatomic, readonly, copy) NSString *token;
@property (nonatomic, readonly) NSUInteger linesReceived;
@property (nonatomic, readonly, strong) NSScrollView *outputScrollView;
@property (nonatomic, readonly, strong) NSTextView *outputView;
/// The input, an NSTextView as Atlantis's is, so unsent text lives in the
/// view and not in a window's field editor.
@property (nonatomic, readonly, strong) NSTextView *inputView;
/// Each viewWillMoveToWindow: and viewDidMoveToWindow call, as
/// "will:nil", "will:window", "did:nil", or "did:window".
@property (nonatomic, readonly, copy) NSArray<NSString *> *windowMoveLog;

- (void)appendLine:(NSString *)line;
- (void)clearWindowMoveLog;

@end

NS_SWIFT_UI_ACTOR
@interface SpikeSpawn : NSObject <RDNestedViewDescriptor>

- (instancetype)initWithPath:(NSString *)path NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;

@property (nonatomic, readonly, strong) SpikeSpawnView *spawnView;
/// Whether the spawn's world is connected (V1).
@property (nonatomic) BOOL live;
@property (nonatomic) NSUInteger weight;
@property (nonatomic, readonly) NSUInteger focusCount;
@property (nonatomic, readonly) NSUInteger unfocusCount;
@property (nonatomic, readonly) NSUInteger closeCount;
/// When set, each focus, unfocus, and close appends "focus:<path>",
/// "unfocus:<path>", or "close:<path>", so a test can share one log among
/// spawns and check the order.
@property (nonatomic, strong, nullable) NSMutableArray<NSString *> *eventLog;

@end

NS_ASSUME_NONNULL_END
