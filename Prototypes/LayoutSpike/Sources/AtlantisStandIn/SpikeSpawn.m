#import "SpikeSpawn.h"

#if !__has_feature(objc_arc)
#error "AtlantisStandIn needs ARC."
#endif

NSNotificationName const RDLemuriaHasNewActivityNotification = @"RDLemuriaHasNewActivityNotification";
NSNotificationName const RDLemuriaHasNoActivityNotification = @"RDLemuriaHasNoActivityNotification";
NSNotificationName const RDLemuriaViewSelectionDidChange = @"RDLemuriaViewSelectionDidChange";

@implementation SpikeSpawnView {
    NSMutableArray<NSString *> *_windowMoveLog;
}

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        _token = [[NSUUID UUID] UUIDString];
        _windowMoveLog = [NSMutableArray array];

        _outputScrollView = [NSTextView scrollableTextView];
        _outputView = (NSTextView *)_outputScrollView.documentView;
        _outputView.editable = NO;
        _outputScrollView.translatesAutoresizingMaskIntoConstraints = NO;

        NSScrollView *inputScroll = [NSTextView scrollableTextView];
        _inputView = (NSTextView *)inputScroll.documentView;
        inputScroll.translatesAutoresizingMaskIntoConstraints = NO;

        [self addSubview:_outputScrollView];
        [self addSubview:inputScroll];
        [NSLayoutConstraint activateConstraints:@[
            [_outputScrollView.topAnchor constraintEqualToAnchor:self.topAnchor],
            [_outputScrollView.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [_outputScrollView.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
            [inputScroll.topAnchor constraintEqualToAnchor:_outputScrollView.bottomAnchor],
            [inputScroll.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [inputScroll.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
            [inputScroll.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
            [inputScroll.heightAnchor constraintEqualToConstant:60],
        ]];
    }
    return self;
}

- (NSArray<NSString *> *)windowMoveLog {
    return [_windowMoveLog copy];
}

- (void)clearWindowMoveLog {
    [_windowMoveLog removeAllObjects];
}

- (void)appendLine:(NSString *)line {
    _linesReceived += 1;
    NSAttributedString *text = [[NSAttributedString alloc] initWithString:[line stringByAppendingString:@"\n"]];
    [_outputView.textStorage appendAttributedString:text];
}

- (void)viewWillMoveToWindow:(NSWindow *)newWindow {
    [super viewWillMoveToWindow:newWindow];
    [_windowMoveLog addObject:newWindow ? @"will:window" : @"will:nil"];
}

- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    [_windowMoveLog addObject:self.window ? @"did:window" : @"did:nil"];
}

@end

@implementation SpikeSpawn {
    NSString *_path;
}

- (instancetype)initWithPath:(NSString *)path {
    self = [super init];
    if (self) {
        _path = [path copy];
        _spawnView = [[SpikeSpawnView alloc] initWithFrame:NSMakeRect(0, 0, 480, 360)];
    }
    return self;
}

- (NSString *)description {
    return [NSString stringWithFormat:@"<SpikeSpawn: %@>", _path];
}

- (NSString *)viewUID {
    return [@"Atlantis.spawn:" stringByAppendingString:_path];
}

- (NSString *)viewPath {
    return _path;
}

- (NSString *)viewName {
    return [_path componentsSeparatedByString:@":"].lastObject;
}

- (NSUInteger)viewWeight {
    return _weight;
}

- (NSImage *)viewIcon {
    return [NSImage imageWithSystemSymbolName:@"terminal" accessibilityDescription:nil];
}

- (NSView *)view {
    return _spawnView;
}

/// Atlantis's spawn also checks that the app is active. Hosted tests run
/// inactive, so the stand-in always takes focus.
- (void)viewWasFocused {
    _focusCount += 1;
    [_eventLog addObject:[@"focus:" stringByAppendingString:_path]];
    [_spawnView.window makeFirstResponder:_spawnView.inputView];
}

- (void)viewWasUnfocused {
    _unfocusCount += 1;
    [_eventLog addObject:[@"unfocus:" stringByAppendingString:_path]];
}

- (void)close {
    _closeCount += 1;
    [_eventLog addObject:[@"close:" stringByAppendingString:_path]];
}

- (BOOL)isLive {
    return _live;
}

- (BOOL)isLiveSelf {
    return _live;
}

- (NSString *)closeInfoString {
    return [_path containsString:@":"] ? @"" : @"Closing this view will disconnect this world, and close its other views.";
}

@end
