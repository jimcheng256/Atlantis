// Characterization tests for the event system, as documented in
// Documentation/Developers/EventSystem.md, EventConditions.md, and
// EventActions.md. Several assertions pin current behavior that the docs
// list as known issues; update them together with the docs when fixing it.

#import <XCTest/XCTest.h>
#import <objc/runtime.h>
#import "RDAtlantisMainController.h"
#import "RDAtlantisWorldInstance.h"
#import "RDAtlantisWorldPreferences.h"
#import "AtlantisState.h"
#import "WorldEvent.h"
#import "AliasEvent.h"
#import "EventCollection.h"
#import "BaseCondition.h"
#import "BaseAction.h"
#import "ConditionClasses.h"
#import "ActionClasses.h"
#import "Action-PerlEval.h"
#import "RDStringPattern.h"
#import "NSStringExtensions.h"
#import "MenuEvent.h"
#import "ToolbarOption.h"
#import "ScriptEventAction.h"
#import "ScriptingDispatch.h"

// Weak references for this manually reference-counted file.
extern id objc_initWeak(id *location, id object);
extern id objc_loadWeakRetained(id *location);
extern void objc_destroyWeak(id *location);

@interface Action_PerlEval (EventSystemTests)
- (id) initWithString:(NSString *)string;
@end

// Counts the event states that are still alive.
static NSInteger liveEventStates;

@interface EventStateMarker : NSObject
@end

@implementation EventStateMarker
+ (void) markState:(AtlantisState *)state
{
    static char key;
    if (!state || objc_getAssociatedObject(state, &key))
        return;
    objc_setAssociatedObject(state, &key, [[[self alloc] init] autorelease], OBJC_ASSOCIATION_RETAIN);
    liveEventStates++;
}
- (void) dealloc
{
    liveEventStates--;
    [super dealloc];
}
@end

@interface StateMarkingToolbarOption : NSObject <ToolbarOption>
@property (nonatomic) NSUInteger calls;
@end

@implementation StateMarkingToolbarOption
- (void) receive:(AtlantisState *)state
{
    self.calls++;
    [EventStateMarker markState:state];
}
- (BOOL) validForState:(AtlantisState *)state { [self receive:state]; return YES; }
- (void) activateWithState:(AtlantisState *)state { [self receive:state]; }
- (NSString *) toolbarItemIdentifier { return @"stateMarking"; }
- (NSToolbarItem *) toolbarItemForState:(AtlantisState *)state
{
    [self receive:state];
    return [[[NSToolbarItem alloc] initWithItemIdentifier:@"stateMarking"] autorelease];
}
@end

@interface StateMarkingMenuEvent : RDMenuEvent
@property (nonatomic) NSUInteger calls;
@end

@implementation StateMarkingMenuEvent
- (void) executeForState:(AtlantisState *)state
{
    self.calls++;
    [EventStateMarker markState:state];
}
@end

@interface RDAtlantisMainController (EventSystemTests)
- (void) toolbarItemClicked:(NSToolbarItem *)item;
- (void) executeMenuItem:(id)sender;
@end

@interface NSObject (EventSystemTestsConfiguration)
- (void) newConditionPicked:(BaseCondition *)condition context:(void *)context;
@end

@interface EventSystemTestWorld : RDAtlantisWorldInstance
@property (nonatomic, retain) NSMutableArray *statusMessages;
@property (nonatomic) BOOL streamOpen;
@end

@implementation EventSystemTestWorld
- (void) closeAndRemove {}
- (BOOL) isConnected { return self.streamOpen || [super isConnected]; }
- (void) handleStatusOutput:(NSString *)string onSpawn:(RDAtlantisSpawn *)spawn
{
    [self.statusMessages addObject:string];
    [super handleStatusOutput:string onSpawn:spawn];
}
@end

/// Stands in for an archived action whose text was never set. It has no text
/// keys, so an action decoded from it has nil for them, as older versions
/// saved (#82, #97).
@interface UnsetActionArchive : NSObject <NSCoding>
@end

@implementation UnsetActionArchive
- (id) initWithCoder:(NSCoder *)coder { return [self init]; }
- (void) encodeWithCoder:(NSCoder *)coder
{
    [coder encodeInt:1 forKey:@"action.register"];
}
@end

@interface EventSystemTests : XCTestCase
@end

@implementation EventSystemTests

#pragma mark Helpers

- (EventSystemTestWorld *) world
{
    // One world for the whole class, never released. A world built only
    // with -initWithWorld:forCharacter:withBasePath: over-releases shared
    // state in -dealloc, which crashed the next test that released one.
    static EventSystemTestWorld *world;
    if (!world) {
        RDAtlantisWorldPreferences *prefs = [[RDAtlantisWorldPreferences alloc] init];
        world = [[EventSystemTestWorld alloc] initWithWorld:prefs forCharacter:nil withBasePath:@"Event Test World"];
        [prefs release];
        [world setInfo:@"Event Test World" forBaseStateKey:@"world.name"];
    }
    return world;
}

- (AtlantisState *) stateForWorld:(RDAtlantisWorldInstance *)world line:(NSString *)line cause:(NSString *)cause
{
    NSMutableAttributedString *string = line ? [[[NSMutableAttributedString alloc] initWithString:line] autorelease] : nil;
    AtlantisState *state = [[[AtlantisState alloc] initWithString:string inWorld:world forSpawn:nil] autorelease];
    [state setExtraData:cause forKey:@"event.cause"];
    return state;
}

- (id) newObjectOfClass:(NSString *)name
{
    Class cls = NSClassFromString(name);
    XCTAssertNotNil(cls, @"%@ is missing", name);
    return [[[cls alloc] init] autorelease];
}

- (BaseCondition *) patternCondition:(NSString *)pattern type:(int)type
{
    BaseCondition *condition = [self newObjectOfClass:@"Condition_StringMatch"];
    [condition setValue:[RDStringPattern patternWithString:pattern type:type] forKey:@"rdPattern"];
    return condition;
}

- (NSArray *) registeredActionClasses
{
    ActionClasses *actions = [[RDAtlantisMainController controller] eventActions];
    NSMutableArray *result = [NSMutableArray array];
    for (unsigned index = 0; index < [actions actionClassCount]; index++)
        [result addObject:[actions classAtIndex:index]];
    return result;
}

// Archives and decodes an object the way Atlantis stores events: a keyed
// archive with secure coding off, because the event classes don't adopt
// NSSecureCoding.
- (id) roundTrip:(id)object
{
    NSError *error = nil;
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:object requiringSecureCoding:NO error:&error];
    XCTAssertNotNil(data, @"%@", error);
    NSKeyedUnarchiver *unarchiver = [[[NSKeyedUnarchiver alloc] initForReadingFromData:data error:&error] autorelease];
    XCTAssertNotNil(unarchiver, @"%@", error);
    unarchiver.requiresSecureCoding = NO;
    id restored = [unarchiver decodeObjectForKey:NSKeyedArchiveRootObjectKey];
    [unarchiver finishDecoding];
    return restored;
}

#pragma mark Registration and configuration

- (void) testRegisteredClassesLoadConfigurationAndArchive
{
    ConditionClasses *conditions = [[RDAtlantisMainController controller] eventConditions];
    ActionClasses *actions = [[RDAtlantisMainController controller] eventActions];
    NSArray *conditionClasses = [conditions conditions];
    NSArray *actionClasses = [self registeredActionClasses];
    XCTAssertEqual([conditionClasses count], (NSUInteger)24);
    XCTAssertEqual([actionClasses count], (NSUInteger)54);

    NSMutableArray *objects = [NSMutableArray array];
    for (unsigned index = 0; index < [conditionClasses count]; index++)
        [objects addObject:[conditions instanceOfClassAtIndex:index]];
    for (unsigned index = 0; index < [actionClasses count]; index++)
        [objects addObject:[actions instanceOfClassAtIndex:index]];
    NSArray *classes = [conditionClasses arrayByAddingObjectsFromArray:actionClasses];
    for (NSUInteger index = 0; index < [classes count]; index++) {
        Class cls = [classes objectAtIndex:index];
        id object = [objects objectAtIndex:index];
        XCTAssertEqualObjects([object class], cls);
        BOOL isCondition = [object isKindOfClass:[BaseCondition class]];
        XCTAssertNoThrow(isCondition ? [object conditionConfigurationView] : [object actionConfigurationView], @"%@", cls);
        id restored = nil;
        XCTAssertNoThrow(restored = [self roundTrip:object], @"%@", cls);
        XCTAssertEqualObjects([restored class], cls);
    }
}

- (void) testRegistriesKeepInitDefaults
{
    // #12: the registries used to skip -init.
    ConditionClasses *conditions = [[RDAtlantisMainController controller] eventConditions];
    ActionClasses *actions = [[RDAtlantisMainController controller] eventActions];
    id (^create)(NSString *) = ^id(NSString *name) {
        Class cls = NSClassFromString(name);
        NSUInteger index = [[conditions conditions] indexOfObject:cls];
        if (index != NSNotFound)
            return [conditions instanceOfClassAtIndex:(unsigned)index];
        return [actions instanceOfClassAtIndex:(unsigned)[[self registeredActionClasses] indexOfObject:cls]];
    };
    XCTAssertEqualObjects([create(@"Condition_Timer") valueForKey:@"rdInterval"], @60);
    XCTAssertEqualObjects([create(@"Condition_WorldIdle") valueForKey:@"rdInterval"], @600);
    XCTAssertEqualObjects([create(@"Condition_ComputerIdle") valueForKey:@"rdInterval"], @600);
    XCTAssertNotNil([create(@"Condition_Negate") valueForKey:@"rdChildCondition"]);
    XCTAssertNotNil([create(@"Condition_CollectedConditions") valueForKey:@"rdConditions"]);
    XCTAssertEqualObjects([create(@"Action_TextSpawn") valueForKey:@"rdCopyText"], @YES);
    XCTAssertEqualObjects([create(@"Action_OpenLog") valueForKey:@"rdLogType"], @"Text");
    XCTAssertEqualObjects([create(@"Action_PerlEval") valueForKey:@"rdLanguage"], @"JavaScript");
    XCTAssertNotNil([create(@"Action_TextSpeak") valueForKey:@"rdSpeaker"]);
}

- (void) testSavedZeroIntervalsStayZero
{
    // A saved zero may be deliberate, so fixing #12 doesn't change it.
    for (NSString *name in @[@"Condition_Timer", @"Condition_WorldIdle", @"Condition_ComputerIdle"]) {
        id condition = [self newObjectOfClass:name];
        [condition setValue:@0 forKey:@"rdInterval"];
        XCTAssertEqualObjects([[self roundTrip:condition] valueForKey:@"rdInterval"], @0, @"%@", name);
    }
}

- (void) testIntervalEditorsExplainAZeroInterval
{
    NSDictionary *notes = @{
        @"Condition_Timer": @"At 0 seconds, this runs on every event, including every line.",
        @"Condition_WorldIdle": @"At 0 seconds, this is always true while the world is connected.",
        @"Condition_ComputerIdle": @"At 0 seconds, this is always true.",
    };
    for (NSString *name in notes) {
        id condition = [self newObjectOfClass:name];
        NSView *view = [condition conditionConfigurationView];
        NSTextField *field = [condition valueForKey:@"rdActualText"];
        NSTextField *note = [condition valueForKey:@"rdZeroIntervalNote"];
        XCTAssertTrue([note isDescendantOf:view], @"%@", name);
        XCTAssertEqualObjects([note stringValue], notes[name]);
        XCTAssertGreaterThanOrEqual(NSWidth([note frame]), [[note cell] cellSize].width, @"%@", name);
        XCTAssertLessThanOrEqual(NSMaxY([note frame]), NSMinY([field frame]), @"%@", name);
        XCTAssertGreaterThanOrEqual(NSMinY([note frame]), 0, @"%@", name);
        XCTAssertLessThanOrEqual(NSMaxY([field frame]), NSMaxY([view bounds]), @"%@", name);
        XCTAssertTrue([note isHidden], @"%@ starts with a default", name);

        // The note follows typing, before the edit is committed.
        for (NSArray *entry in @[ @[ @"", @NO ], @[ @"5", @YES ], @[ @"0", @NO ], @[ @"0.5", @YES ], @[ @"soon", @NO ] ]) {
            [field setStringValue:entry[0]];
            [condition controlTextDidChange:[NSNotification notificationWithName:NSControlTextDidChangeNotification object:field]];
            XCTAssertEqual([note isHidden], [entry[1] boolValue], @"%@ '%@'", name, entry[0]);
            [condition controlTextDidEndEditing:[NSNotification notificationWithName:NSControlTextDidEndEditingNotification object:field]];
            XCTAssertEqual([note isHidden], [entry[1] boolValue], @"%@ '%@'", name, entry[0]);
        }

        // A saved zero shows the note as soon as the editor loads.
        id saved = [self roundTrip:condition];
        [saved conditionConfigurationView];
        XCTAssertFalse([[saved valueForKey:@"rdZeroIntervalNote"] isHidden], @"%@", name);
    }
}

- (void) testConfigurationViewsSetTheDefaultTarget
{
    for (NSString *name in @[@"Action_ClearSpawn", @"Action_StatusSend"]) {
        BaseAction *action = [self newObjectOfClass:name];
        [action actionConfigurationView];
        XCTAssertEqualObjects([action valueForKey:@"rdTarget"], @"%{event.spawn}", @"%@", name);
    }
}

- (void) testComplexConditionKeepsAddedChildren
{
    id group = [self newObjectOfClass:@"Condition_CollectedConditions"];
    [group conditionConfigurationView];
    [group newConditionPicked:[self newObjectOfClass:@"Condition_HasWorld"] context:NULL];
    XCTAssertEqual([[group valueForKey:@"rdConditions"] count], (NSUInteger)1);
    id restored = [self roundTrip:group];
    [restored newConditionPicked:[self newObjectOfClass:@"Condition_HasWorld"] context:NULL];
    XCTAssertEqual([[restored valueForKey:@"rdConditions"] count], (NSUInteger)2);
}

#pragma mark Patterns

- (void) testPatternTypesAgainstLinesWithAndWithoutNewline
{
    RDAtlantisWorldInstance *world = [self world];
    struct { const char *pattern; int type; BOOL withNewline; BOOL withoutNewline; } cases[] = {
        { "hello world", RDPatternBeginsWith, YES, YES },
        { "Hello", RDPatternBeginsWith, NO, NO },
        { "hello world", RDPatternIs, YES, YES },
        { "hello", RDPatternIs, NO, NO },
        { "", RDPatternIs, NO, NO },
        { "world", RDPatternContains, YES, YES },
        { "Hello", RDPatternContains, NO, NO },
        { "^hello world$", RDPatternRegexp, YES, YES },
        { "x*", RDPatternRegexp, NO, NO },
        { "(unclosed", RDPatternRegexp, NO, NO },
    };
    for (size_t index = 0; index < sizeof(cases) / sizeof(cases[0]); index++) {
        NSString *pattern = [NSString stringWithUTF8String:cases[index].pattern];
        BaseCondition *condition = [self patternCondition:pattern type:cases[index].type];
        XCTAssertEqual([condition isTrueForState:[self stateForWorld:world line:@"hello world\n" cause:@"line"]], cases[index].withNewline, @"%@ type %d", pattern, cases[index].type);
        XCTAssertEqual([condition isTrueForState:[self stateForWorld:world line:@"hello world" cause:@"line"]], cases[index].withoutNewline, @"%@ type %d", pattern, cases[index].type);
    }
}

- (void) testWorldIdleWaitsForTheConnectionToBeRecorded
{
    EventSystemTestWorld *world = [self world];
    BaseCondition *idle = [self newObjectOfClass:@"Condition_WorldIdle"];
    [idle setValue:@2 forKey:@"rdInterval"];
    id lastActivity = [[[world lastNetActivity] retain] autorelease];
    BOOL (^isIdle)(void) = ^{
        return [idle isTrueForState:[self stateForWorld:world line:nil cause:@"timer"]];
    };

    // The stream is open, but the last activity predates this connection.
    world.streamOpen = YES;
    [world setValue:nil forKey:@"rdConnectedOn"];
    [world setValue:[NSDate distantPast] forKey:@"rdLastNetActivity"];
    XCTAssertFalse(isIdle());
    AtlantisState *state = [self stateForWorld:world line:nil cause:@"timer"];
    XCTAssertEqualObjects([state extraDataForKey:@"world.connected"], @"-1");

    [world setValue:[NSDate date] forKey:@"rdConnectedOn"];
    [world setValue:[NSDate date] forKey:@"rdLastNetActivity"];
    XCTAssertFalse(isIdle());
    [world setValue:[NSDate dateWithTimeIntervalSinceNow:-3] forKey:@"rdLastNetActivity"];
    XCTAssertTrue(isIdle());

    world.streamOpen = NO;
    XCTAssertFalse(isIdle());
    [world setValue:nil forKey:@"rdConnectedOn"];
    [world setValue:lastActivity forKey:@"rdLastNetActivity"];
}

- (void) testIsPatternIgnoresOneLineTerminator
{
    RDStringPattern *pattern = [RDStringPattern patternWithString:@"hello" type:RDPatternIs];
    for (NSString *match in @[@"hello", @"hello\n", @"hello\r\n"])
        XCTAssertTrue([pattern patternMatchesLine:match], @"%@", match);
    for (NSString *other in @[@"hello\n\n", @"hello \n", @"\nhello", @"hello there\n", @"\n", @""])
        XCTAssertFalse([pattern patternMatchesLine:other], @"%@", other);

    // A pattern that holds a newline itself still needs it.
    RDStringPattern *newline = [RDStringPattern patternWithString:@"hello\n" type:RDPatternIs];
    XCTAssertTrue([newline patternMatchesLine:@"hello\n"]);
    XCTAssertFalse([newline patternMatchesLine:@"hello"]);

    // An empty pattern matches empty text, such as a cleared variable, but
    // not a blank line.
    RDStringPattern *empty = [RDStringPattern patternWithString:@"" type:RDPatternIs];
    XCTAssertTrue([empty patternMatchesLine:@""]);
    XCTAssertFalse([empty patternMatchesLine:@"\n"]);

    // Spawns match exactly, so their routing doesn't change.
    XCTAssertTrue([pattern patternMatchesString:@"hello"]);
    XCTAssertFalse([pattern patternMatchesString:@"hello\n"]);
}

- (void) testRegexCapturesAndExpandedPatterns
{
    RDAtlantisWorldInstance *world = [self world];
    AtlantisState *state = [self stateForWorld:world line:@"Alice pages: hi\n" cause:@"line"];
    XCTAssertTrue([[self patternCondition:@"^(\\w+) (pages|says)(!)?: (.*)$" type:RDPatternRegexp] isTrueForState:state]);
    NSArray *expected = @[@"Alice pages: hi", @"Alice", @"pages", @"", @"hi"];
    XCTAssertEqualObjects([state extraDataForKey:@"RDRegexpMatchData"], expected);
    XCTAssertEqualObjects([@"%{regexp.1}/%{regexp.3}/%{regexp.9}" expandWithDataIn:[state data]], @"Alice//");

    state = [self stateForWorld:world line:@"Event Test World says hi\n" cause:@"line"];
    XCTAssertTrue([[self patternCondition:@"%{world.name}" type:RDPatternContains] isTrueForState:state]);
}

#pragma mark Lifetimes

- (void) testScriptActionReleasesItsString
{
    id releasedString = nil;
    @autoreleasepool {
        NSMutableString *source = [NSMutableString stringWithString:@"ScriptBridge.log('a script long enough to be a heap string')"];
        Action_PerlEval *action = [[Action_PerlEval alloc] initWithString:source];
        NSString *copy = [action valueForKey:@"rdString"];
        XCTAssertEqualObjects(copy, source);
        XCTAssertNotEqual((id)copy, (id)source);
        XCTAssertNotNil([action valueForKey:@"rdLanguage"]);
        objc_initWeak(&releasedString, copy);
        [action release];
    }
    id survivor = objc_loadWeakRetained(&releasedString);
    XCTAssertNil(survivor, @"The action's string outlived it");
    [survivor release];
    objc_destroyWeak(&releasedString);
}

#pragma mark Event evaluation

- (void) testOrEvaluatesEveryCondition
{
    RDAtlantisWorldInstance *world = [self world];
    WorldEvent *event = [[[WorldEvent alloc] init] autorelease];
    [event eventSetEnabled:YES];
    [event eventAddCondition:[self patternCondition:@"^(Alice)" type:RDPatternRegexp]];
    [event eventAddCondition:[self patternCondition:@"(pages)" type:RDPatternRegexp]];

    AtlantisState *state = [self stateForWorld:world line:@"Alice pages: hi\n" cause:@"line"];
    XCTAssertTrue([event shouldExecute:state]);
    NSArray *lastMatch = @[@"pages", @"pages"];
    XCTAssertEqualObjects([state extraDataForKey:@"RDRegexpMatchData"], lastMatch);

    [event eventSetConditionsAnded:YES];
    XCTAssertFalse([event shouldExecute:[self stateForWorld:world line:@"Bob says: hi\n" cause:@"line"]]);
}

- (void) testNewAndConditionlessEvents
{
    WorldEvent *event = [[[WorldEvent alloc] init] autorelease];
    XCTAssertFalse([event eventIsEnabled]);
    XCTAssertFalse([event eventConditionsAnded]);
    [event eventSetEnabled:YES];
    XCTAssertFalse([event shouldExecute:[self stateForWorld:[self world] line:@"x\n" cause:@"line"]]);
}

- (void) testTimerUsesLastRunTimeForAnyCause
{
    RDAtlantisWorldInstance *world = [self world];
    for (NSNumber *interval in @[@60, @0]) {
        BaseCondition *timer = [self newObjectOfClass:@"Condition_Timer"];
        [timer setValue:interval forKey:@"rdInterval"];
        WorldEvent *event = [[[WorldEvent alloc] init] autorelease];
        [event eventSetEnabled:YES];
        [event eventAddCondition:timer];

        XCTAssertTrue([event shouldExecute:[self stateForWorld:world line:nil cause:@"timer"]]);
        [event executeForState:[self stateForWorld:world line:nil cause:@"timer"]];
        // A zero interval has always passed, so the timer stays true.
        BOOL repeats = [interval isEqual:@0];
        XCTAssertEqual([event shouldExecute:[self stateForWorld:world line:nil cause:@"timer"]], repeats);
        XCTAssertEqual([event shouldExecute:[self stateForWorld:world line:@"x\n" cause:@"line"]], repeats);
        // Outside a WorldEvent there's no last-run time, so it's false.
        XCTAssertFalse([timer isTrueForState:[self stateForWorld:world line:nil cause:@"timer"]]);
    }
}

- (void) testLogicConditions
{
    AtlantisState *state = [self stateForWorld:[self world] line:@"x\n" cause:@"line"];
    BaseCondition *negate = [self newObjectOfClass:@"Condition_Negate"];
    BaseCondition *child = [negate valueForKey:@"rdChildCondition"];
    XCTAssertEqual([negate isTrueForState:state], (BOOL)![child isTrueForState:state]);

    BaseCondition *group = [self newObjectOfClass:@"Condition_CollectedConditions"];
    XCTAssertFalse([group isTrueForState:state]);
    [group setValue:@YES forKey:@"rdConditionsAnded"];
    XCTAssertTrue([group isTrueForState:state]);
}

#pragma mark Variables

- (void) testVariableMatchIsFalseForUnsetNames
{
    AtlantisState *state = [self stateForWorld:[self world] line:@"x\n" cause:@"line"];
    BaseCondition *(^matcher)(NSString *) = ^BaseCondition *(NSString *name) {
        BaseCondition *condition = [self newObjectOfClass:@"Condition_VariableMatch"];
        [condition setValue:name forKey:@"rdVariableName"];
        [condition setValue:[RDStringPattern patternWithString:@"Event" type:RDPatternBeginsWith] forKey:@"rdPattern"];
        return condition;
    };
    XCTAssertTrue([matcher(@"world.name") isTrueForState:state]);
    XCTAssertFalse([matcher(@"command.data") isTrueForState:state]);
    XCTAssertFalse([matcher(@"temp.unsetvariable") isTrueForState:state]);
    // #44: names shorter than "command." used to throw.
    for (NSString *name in @[ @"temp.hp", @"nothere", @"temp.", @"temp", @"" ]) {
        BOOL result = YES;
        XCTAssertNoThrow(result = [matcher(name) isTrueForState:state], @"%@", name);
        XCTAssertFalse(result, @"%@", name);
    }
    XCTAssertFalse([matcher(nil) isTrueForState:state]);

    NSString *shortName = [@"q" stringByAppendingString:[[[NSUUID UUID] UUIDString] substringToIndex:1]];
    [[RDAtlantisMainController controller] setStateVar:@"Event" forKey:shortName];
    XCTAssertTrue([matcher([@"temp." stringByAppendingString:shortName]) isTrueForState:state]);
}

- (void) testExpansionRules
{
    NSDictionary *data = @{ @"world.name": @"Jeanne@Firan",
                            @"RDCommandParams": [@"-quiet -v 2 go" optionsFromString] };
    XCTAssertEqualObjects([@"%{world.name:4}" expandWithDataIn:data], @"Jean...");
    XCTAssertEqualObjects([@"%{nope.var}" expandWithDataIn:data], @"<Unknown Variable: 'nope.var'>");
    XCTAssertEqualObjects([@"50%{ %{world.name" expandWithDataIn:data], @"50%{ %{world.name");
    XCTAssertEqualObjects([@"%{command.data}|%{command.v}|%{command.quiet}|%{command.absent}" expandWithDataIn:data], @"go|2|0|0");
    XCTAssertEqualObjects([@"%{}" expandWithDataIn:data], @"<Unknown Variable: ''>");

    // A bare name of one to four characters that isn't in the event's data
    // falls back to the temporary variable of the same name.
    NSString *tag = [[[NSUUID UUID] UUIDString] stringByReplacingOccurrencesOfString:@"-" withString:@""];
    NSString *shortName = [@"q" stringByAppendingString:[tag substringToIndex:3]];
    NSString *unsetName = [@"z" stringByAppendingString:[tag substringWithRange:NSMakeRange(3, 3)]];
    [[RDAtlantisMainController controller] setStateVar:@"short" forKey:shortName];
    NSString *shortTemplate = [NSString stringWithFormat:@"%%{%@}", shortName];
    NSString *unsetTemplate = [NSString stringWithFormat:@"%%{%@}", unsetName];
    NSString *unknown = [NSString stringWithFormat:@"<Unknown Variable: '%@'>", unsetName];
    XCTAssertEqualObjects([shortTemplate expandWithDataIn:data], @"short");
    XCTAssertEqualObjects([unsetTemplate expandWithDataIn:data], unknown);

    NSString *time = [@"%{datetime.time}" expandWithDataIn:data];
    XCTAssertEqual([[time componentsSeparatedByString:@"."] count], (NSUInteger)3, @"%@", time);
}

- (void) testOptionParsing
{
    NSDictionary *options = [@"-name \"Bob Smith\" -v=3 -quiet hi there" optionsFromString];
    XCTAssertEqualObjects(options[@"name"], @"Bob Smith");
    NSDictionary *flags = [@"-quiet -v=3 hi there" optionsFromString];
    XCTAssertEqualObjects(flags[@"quiet"], @"");
    XCTAssertEqualObjects(flags[@"v"], @"3");
    XCTAssertEqualObjects(flags[@"RDOptsMainData"], @"hi there");
    // An option always takes the next word as its value.
    NSDictionary *greedy = [@"-quiet hi there" optionsFromString];
    XCTAssertEqualObjects(greedy[@"quiet"], @"hi");
    XCTAssertEqualObjects(greedy[@"RDOptsMainData"], @"there");
    XCTAssertEqualObjects([@"go -v 2" optionsFromString][@"RDOptsMainData"], @"go -v 2");
    XCTAssertNil([@"-a -b" optionsFromString][@"b"]);

    // #45: a quoted value used to leave the parser in its quoted state, so
    // the next unquoted value ran to the end of the input.
    XCTAssertEqualObjects(options[@"v"], @"3");
    XCTAssertEqualObjects(options[@"quiet"], @"hi");
    XCTAssertEqualObjects(options[@"RDOptsMainData"], @"there");
    NSDictionary *after = [@"-name \"Bob\" -v 3 hi" optionsFromString];
    XCTAssertEqualObjects(after[@"name"], @"Bob");
    XCTAssertEqualObjects(after[@"v"], @"3");
    XCTAssertEqualObjects(after[@"RDOptsMainData"], @"hi");
    NSDictionary *quoted = [@"-a \"x\" -b \"y z\" text" optionsFromString];
    XCTAssertEqualObjects(quoted[@"a"], @"x");
    XCTAssertEqualObjects(quoted[@"b"], @"y z");
    XCTAssertEqualObjects(quoted[@"RDOptsMainData"], @"text");
}

/// An alias that sets a global temporary variable to `value`.
- (AliasEvent *) aliasNamed:(NSString *)name setting:(NSString *)variable to:(NSString *)value enabled:(BOOL)enabled
{
    AliasEvent *alias = [[[AliasEvent alloc] init] autorelease];
    [alias eventSetName:name];
    [alias eventSetEnabled:enabled];
    BaseAction *action = [self newObjectOfClass:@"Action_SetTempVar"];
    [action setValue:variable forKey:@"rdVariableName"];
    [action setValue:value forKey:@"rdVariableValue"];
    [alias eventAddAction:action];
    return alias;
}

- (void) testDisabledAliasesDontRun
{
    EventSystemTestWorld *world = [self world];
    RDAtlantisMainController *controller = [RDAtlantisMainController controller];
    RDAtlantisWorldPreferences *globalWorld = [controller globalWorld];
    NSString *tag = [[[NSUUID UUID] UUIDString] stringByReplacingOccurrencesOfString:@"-" withString:@""];
    NSString *name = [@"alias" stringByAppendingString:tag];
    NSString *command = [@"/" stringByAppendingString:name];
    NSArray *savedAliases = [[[world valueForKey:@"rdAliases"] retain] autorelease];
    id savedGlobals = [[[globalWorld preferenceForKey:@"atlantis.aliases" withCharacter:nil fallback:NO] retain] autorelease];

    AliasEvent *(^alias)(NSString *, BOOL) = ^AliasEvent *(NSString *value, BOOL enabled) {
        return [self aliasNamed:name setting:tag to:value enabled:enabled];
    };
    void (^setGlobals)(NSArray *) = ^(NSArray *aliases) {
        EventCollection *collection = [[[EventCollection alloc] init] autorelease];
        for (AliasEvent *event in aliases)
            [collection addEvent:event];
        [globalWorld setPreference:collection forKey:@"atlantis.aliases" withCharacter:nil];
    };
    // Returns the value set by the alias that ran, or "" if none did.
    NSString *(^run)(NSArray *) = ^NSString *(NSArray *worldAliases) {
        [[controller valueForKey:@"rdTempStateVars"] setObject:@"" forKey:tag];
        [world setValue:worldAliases forKey:@"rdAliases"];
        world.statusMessages = [NSMutableArray array];
        [world processInputString:command onSpawn:nil];
        return [controller tempStateVarForKey:tag];
    };
    NSString *disabled = [NSString stringWithFormat:@"Unknown command '%@'. The alias with that name is disabled.\n", name];
    NSString *unknown = [NSString stringWithFormat:@"Unknown command '%@'\n", name];

    @try {
        setGlobals(@[]);
        XCTAssertEqualObjects(run(@[ alias(@"world", YES) ]), @"world");
        XCTAssertEqualObjects(world.statusMessages, @[]);

        // #46: a disabled world alias used to run.
        XCTAssertEqualObjects(run(@[ alias(@"world", NO) ]), @"");
        XCTAssertEqualObjects(world.statusMessages, @[ disabled ]);
        XCTAssertEqualObjects(run(@[ alias(@"first", NO), alias(@"second", YES) ]), @"second");

        // It doesn't hide an enabled global alias with the same name.
        setGlobals(@[ alias(@"global", YES) ]);
        XCTAssertEqualObjects(run(@[ alias(@"world", NO) ]), @"global");
        XCTAssertEqualObjects(world.statusMessages, @[]);
        XCTAssertEqualObjects(run(@[ alias(@"world", YES) ]), @"world");

        setGlobals(@[ alias(@"global", NO) ]);
        XCTAssertEqualObjects(run(@[]), @"");
        XCTAssertEqualObjects(world.statusMessages, @[ disabled ]);

        setGlobals(@[]);
        XCTAssertEqualObjects(run(@[]), @"");
        XCTAssertEqualObjects(world.statusMessages, @[ unknown ]);
    }
    @finally {
        [world setValue:savedAliases forKey:@"rdAliases"];
        if (savedGlobals)
            [globalWorld setPreference:savedGlobals forKey:@"atlantis.aliases" withCharacter:nil];
        else
            [globalWorld removePreferenceForKey:@"atlantis.aliases" withCharacter:nil];
        world.statusMessages = nil;
    }
}

- (BaseAction *) replaceRegister:(int)number with:(NSString *)text
{
    BaseAction *action = [self newObjectOfClass:@"Action_Substitute"];
    [action setValue:@(number) forKey:@"rdRegister"];
    [action setValue:text forKey:@"rdReplaceWith"];
    return action;
}

- (void) testReplacingRegisterZeroRewritesTheMatchFromOtherRegisters
{
    // #51: the way to change several registers at once. The template's
    // registers come from the original match, in any order.
    AtlantisState *state = [self stateForWorld:[self world] line:@"> Bob says, \"hi\" <\n" cause:@"line"];
    NSUInteger name = [[[state stringData] string] rangeOfString:@"Bob"].location;
    NSUInteger said = [[[state stringData] string] rangeOfString:@"hi"].location;
    [[state stringData] addAttribute:@"name" value:@YES range:NSMakeRange(name, 3)];
    [[state stringData] addAttribute:@"said" value:@YES range:NSMakeRange(said, 2)];
    XCTAssertTrue([[self patternCondition:@"(\\w+) says, \"(.*)\"" type:RDPatternRegexp] isTrueForState:state]);
    [[self replaceRegister:0 with:@"%{regexp.2} (said %{regexp.1}, %{regexp.2})"] executeForState:state];
    XCTAssertEqualObjects([[state stringData] string], @"> hi (said Bob, hi) <\n");

    // The new text takes the style of the first character it replaces, so a
    // register's own style is lost.
    NSRange range;
    XCTAssertNotNil([[state stringData] attribute:@"name" atIndex:2 effectiveRange:&range]);
    XCTAssertTrue(NSEqualRanges(range, NSMakeRange(2, 17)), @"%@", NSStringFromRange(range));
    XCTAssertNil([[state stringData] attribute:@"said" atIndex:2 effectiveRange:NULL]);
}

- (void) testReplacingARegisterPastTheEndOfTheLineLeavesItAlone
{
    // #51: replacements use the match's original positions. One that no
    // longer fits used to throw, which skipped the rest of the event.
    NSString *variable = [@"eventTest" stringByAppendingString:[[NSUUID UUID] UUIDString]];
    BaseAction *last = [self newObjectOfClass:@"Action_SetTempVar"];
    [last setValue:variable forKey:@"rdVariableName"];
    [last setValue:@"ran" forKey:@"rdVariableValue"];
    AtlantisState *state = [self stateForWorld:[self world] line:@"Bob says, \"hello\"\n" cause:@"line"];
    WorldEvent *event = [[[WorldEvent alloc] init] autorelease];
    [event eventSetEnabled:YES];
    [event eventAddCondition:[self patternCondition:@"^(\\w+) says, \"(.*)\"" type:RDPatternRegexp]];
    [event eventAddAction:[self replaceRegister:0 with:@"short"]];
    [event eventAddAction:[self replaceRegister:2 with:@"[redacted]"]];
    [event eventAddAction:last];
    XCTAssertTrue([event shouldExecute:state]);
    XCTAssertNoThrow([event executeForState:state]);
    XCTAssertEqualObjects([[state stringData] string], @"short\n");
    XCTAssertEqualObjects([[RDAtlantisMainController controller] tempStateVarForKey:variable], @"ran");

    // A range that ends exactly at the end of the line still fits.
    AtlantisState *whole = [self stateForWorld:[self world] line:@"Bob waves" cause:@"line"];
    XCTAssertTrue([[self patternCondition:@"(\\w+)$" type:RDPatternRegexp] isTrueForState:whole]);
    [[self replaceRegister:1 with:@"nods"] executeForState:whole];
    XCTAssertEqualObjects([[whole stringData] string], @"Bob nods");
}

- (void) testVariableVisibilityWithinAnEvent
{
    RDAtlantisWorldInstance *world = [self world];
    RDAtlantisMainController *controller = [RDAtlantisMainController controller];
    NSString *tag = [[[NSUUID UUID] UUIDString] stringByReplacingOccurrencesOfString:@"-" withString:@""];
    NSString *global = [@"eventTestGlobal" stringByAppendingString:tag];
    NSString *perWorld = [@"eventTestWorld" stringByAppendingString:tag];
    BaseAction *(^set)(int, NSString *, NSString *) = ^BaseAction *(int scope, NSString *name, NSString *value) {
        BaseAction *action = [self newObjectOfClass:@"Action_SetTempVar"];
        [action setValue:name forKey:@"rdVariableName"];
        [action setValue:value forKey:@"rdVariableValue"];
        [action setValue:@(scope) forKey:@"rdVariableType"];
        return action;
    };

    WorldEvent *event = [[[WorldEvent alloc] init] autorelease];
    [event eventAddAction:set(0, global, @"global")];
    [event eventAddAction:set(1, perWorld, @"world")];
    [event eventAddAction:set(0, [global stringByAppendingString:@"SeenGlobal"], [NSString stringWithFormat:@"%%{temp.%@}", global])];
    [event eventAddAction:set(0, [global stringByAppendingString:@"SeenWorld"], [NSString stringWithFormat:@"%%{worldtemp.%@}", perWorld])];
    [event executeForState:[self stateForWorld:world line:nil cause:@"timer"]];
    XCTAssertEqualObjects([controller tempStateVarForKey:[global stringByAppendingString:@"SeenGlobal"]], @"global");
    XCTAssertTrue([[controller tempStateVarForKey:[global stringByAppendingString:@"SeenWorld"]] hasPrefix:@"<Unknown Variable:"]);

    WorldEvent *next = [[[WorldEvent alloc] init] autorelease];
    [next eventAddAction:set(0, [global stringByAppendingString:@"NextWorld"], [NSString stringWithFormat:@"%%{worldtemp.%@}", perWorld])];
    [next executeForState:[self stateForWorld:world line:nil cause:@"timer"]];
    XCTAssertEqualObjects([controller tempStateVarForKey:[global stringByAppendingString:@"NextWorld"]], @"world");
}

#pragma mark Missing fields

- (void) testSetVariableWithABlankNameOrValue
{
    EventSystemTestWorld *world = [self world];
    RDAtlantisMainController *controller = [RDAtlantisMainController controller];
    NSString *tag = [@"blank" stringByAppendingString:[[NSUUID UUID] UUIDString]];
    BaseAction *(^set)(int, NSString *, NSString *) = ^BaseAction *(int scope, NSString *name, NSString *value) {
        BaseAction *action = [self newObjectOfClass:@"Action_SetTempVar"];
        [action setValue:name forKey:@"rdVariableName"];
        [action setValue:value forKey:@"rdVariableValue"];
        [action setValue:@(scope) forKey:@"rdVariableType"];
        return action;
    };
    AtlantisState *state = [self stateForWorld:world line:nil cause:@"timer"];
    NSDictionary *(^saved)(void) = ^NSDictionary *{
        return [[world preferences] preferenceForKey:@"atlantis.userconf" withCharacter:nil fallback:NO];
    };

    // #81: a value that was never set is stored as an empty string.
    world.statusMessages = [NSMutableArray array];
    for (int scope = 0; scope < 3; scope++)
        XCTAssertNoThrow([set(scope, tag, nil) executeForState:state], @"scope %d", scope);
    XCTAssertEqualObjects([controller tempStateVarForKey:tag], @"");
    XCTAssertEqualObjects([[world baseStateInfo] objectForKey:[@"worldtemp." stringByAppendingString:tag]], @"");
    XCTAssertEqualObjects([saved() objectForKey:tag], @"");
    XCTAssertEqualObjects(world.statusMessages, @[]);

    // A blank name stores nothing, and warns once if there's a value.
    for (int scope = 0; scope < 3; scope++) {
        for (NSString *name in @[ [NSNull null], @"" ]) {
            NSString *actual = (id)name == [NSNull null] ? nil : name;
            NSDictionary *savedBefore = [[saved() copy] autorelease];
            NSDictionary *infoBefore = [[[world baseStateInfo] copy] autorelease];
            NSDictionary *tempBefore = [[[controller tempStateVars] copy] autorelease];
            world.statusMessages = [NSMutableArray array];

            BaseAction *blank = set(scope, actual, nil);
            XCTAssertNoThrow([blank executeForState:state], @"scope %d", scope);
            XCTAssertEqual([world.statusMessages count], (NSUInteger)0);

            BaseAction *valued = set(scope, actual, @"value");
            XCTAssertNoThrow([valued executeForState:state], @"scope %d", scope);
            XCTAssertNoThrow([valued executeForState:state], @"scope %d", scope);
            XCTAssertEqual([world.statusMessages count], (NSUInteger)1, @"%@", world.statusMessages);

            XCTAssertEqualObjects(saved(), savedBefore);
            XCTAssertEqualObjects([world baseStateInfo], infoBefore);
            XCTAssertEqualObjects([controller tempStateVars], tempBefore);
        }
    }
    world.statusMessages = nil;
}

- (id) savedSubstituteWithoutReplacement
{
    return [self savedActionWithoutText:@"Action_Substitute"];
}

- (id) savedActionWithoutText:(NSString *)className
{
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:[[[UnsetActionArchive alloc] init] autorelease]
                                        requiringSecureCoding:NO error:NULL];
    NSKeyedUnarchiver *unarchiver = [[[NSKeyedUnarchiver alloc] initForReadingFromData:data error:NULL] autorelease];
    unarchiver.requiresSecureCoding = NO;
    [unarchiver setClass:NSClassFromString(className) forClassName:@"UnsetActionArchive"];
    id result = [unarchiver decodeObjectForKey:NSKeyedArchiveRootObjectKey];
    [unarchiver finishDecoding];
    return result;
}

- (NSString *) lineAfterSubstitute:(BaseAction *)action
{
    AtlantisState *state = [self stateForWorld:[self world] line:@"Bob waves\n" cause:@"line"];
    XCTAssertTrue([[self patternCondition:@"^(\\w+) waves" type:RDPatternRegexp] isTrueForState:state]);
    XCTAssertNoThrow([action executeForState:state]);
    return [[state stringData] string];
}

- (void) endEditing:(NSTextField *)field of:(id)action
{
    [action controlTextDidEndEditing:[NSNotification notificationWithName:NSControlTextDidEndEditingNotification object:field]];
}

- (void) testNewSubstituteDefaultsToAnEmptyReplacement
{
    id action = [self newObjectOfClass:@"Action_Substitute"];
    [action setValue:@1 forKey:@"rdRegister"];
    XCTAssertEqualObjects([self lineAfterSubstitute:action], @" waves\n");
    XCTAssertEqualObjects([self lineAfterSubstitute:[self roundTrip:action]], @" waves\n");
}

- (void) testSavedSubstituteWithoutReplacementWarnsAndKeepsTheLine
{
    EventSystemTestWorld *world = [self world];
    id action = [self savedSubstituteWithoutReplacement];
    world.statusMessages = [NSMutableArray array];
    XCTAssertEqualObjects([self lineAfterSubstitute:action], @"Bob waves\n");
    XCTAssertEqualObjects([self lineAfterSubstitute:action], @"Bob waves\n");
    XCTAssertEqual([world.statusMessages count], (NSUInteger)1, @"%@", world.statusMessages);
    world.statusMessages = nil;

    // Viewing it, leaving the untouched field, and saving keep it unset.
    [action actionConfigurationView];
    [self endEditing:[action valueForKey:@"rdSubstitutionField"] of:action];
    XCTAssertEqualObjects([self lineAfterSubstitute:action], @"Bob waves\n");
    XCTAssertEqualObjects([self lineAfterSubstitute:[self roundTrip:action]], @"Bob waves\n");
}

- (void) testSubstituteEditorExplainsABlankReplacement
{
    NSString *deletes = @"An empty string will delete the text.";
    NSString *unset = @"No replacement is set, so this action does nothing.";
    NSNotification *(^changed)(NSTextField *) = ^NSNotification *(NSTextField *field) {
        return [NSNotification notificationWithName:NSControlTextDidChangeNotification object:field];
    };

    id action = [self newObjectOfClass:@"Action_Substitute"];
    NSView *view = [action actionConfigurationView];
    NSTextField *field = [action valueForKey:@"rdSubstitutionField"];
    NSTextField *note = [action valueForKey:@"rdReplacementNote"];
    XCTAssertTrue([note isDescendantOf:view]);
    XCTAssertGreaterThanOrEqual(NSMinY([note frame]), 0);
    XCTAssertLessThanOrEqual(NSMaxY([note frame]), NSMaxY([view bounds]));
    XCTAssertGreaterThanOrEqual(NSWidth([note frame]), [[note cell] cellSize].width);
    for (NSView *sibling in [view subviews])
        XCTAssertTrue(sibling == note || !NSIntersectsRect([sibling frame], [note frame]), @"%@", sibling);
    XCTAssertFalse([note isHidden]);
    XCTAssertEqualObjects([note stringValue], deletes);

    [field setStringValue:@"x"];
    [action controlTextDidChange:changed(field)];
    XCTAssertTrue([note isHidden]);
    [field setStringValue:@""];
    [action controlTextDidChange:changed(field)];
    XCTAssertFalse([note isHidden]);

    // Typing in a saved, unset field and clearing it makes it a deletion.
    id saved = [self savedSubstituteWithoutReplacement];
    [saved actionConfigurationView];
    field = [saved valueForKey:@"rdSubstitutionField"];
    note = [saved valueForKey:@"rdReplacementNote"];
    XCTAssertFalse([note isHidden]);
    XCTAssertEqualObjects([note stringValue], unset);
    XCTAssertGreaterThanOrEqual(NSWidth([note frame]), [[note cell] cellSize].width);
    [field setStringValue:@"x"];
    [saved controlTextDidChange:changed(field)];
    [field setStringValue:@""];
    [saved controlTextDidChange:changed(field)];
    [self endEditing:field of:saved];
    XCTAssertEqualObjects([note stringValue], deletes);
    XCTAssertEqualObjects([self lineAfterSubstitute:saved], @" waves\n");
}

- (void) testDisplayStatusTextWithoutTextShowsAnEmptyLine
{
    EventSystemTestWorld *world = [self world];
    AtlantisState *state = [self stateForWorld:world line:nil cause:@"timer"];
    for (BaseAction *action in @[[self newObjectOfClass:@"Action_StatusSend"], [self savedActionWithoutText:@"Action_StatusSend"]]) {
        [action setValue:@"" forKey:@"rdTarget"];
        world.statusMessages = [NSMutableArray array];
        [action executeForState:state];
        XCTAssertEqualObjects(world.statusMessages, @[@"\n"]);
    }
    world.statusMessages = nil;
}

- (void) testOpenSpecificLogfileWithoutAFilenameWarnsOnce
{
    EventSystemTestWorld *world = [self world];
    AtlantisState *state = [self stateForWorld:world line:nil cause:@"timer"];
    id blank = [self newObjectOfClass:@"Action_OpenLog"];
    [blank setValue:@"" forKey:@"rdPath"];
    for (BaseAction *action in @[[self newObjectOfClass:@"Action_OpenLog"], blank, [self savedActionWithoutText:@"Action_OpenLog"]]) {
        world.statusMessages = [NSMutableArray array];
        [action executeForState:state];
        [action executeForState:state];
        XCTAssertEqual([world.statusMessages count], (NSUInteger)1, @"%@", world.statusMessages);
        XCTAssertTrue([[world.statusMessages firstObject] containsString:@"no filename"], @"%@", world.statusMessages);
    }
    world.statusMessages = nil;
}

/// Types in `field` the way AppKit reports it: a change, then the end of editing.
- (void) type:(NSString *)text in:(NSTextField *)field of:(id)action
{
    [field setStringValue:text];
    [action controlTextDidChange:[NSNotification notificationWithName:NSControlTextDidChangeNotification object:field]];
    [self endEditing:field of:action];
}

- (void) checkNote:(NSTextField *)note in:(NSView *)view says:(NSString *)text
{
    XCTAssertTrue([note isDescendantOf:view]);
    XCTAssertFalse([note isHidden]);
    XCTAssertEqualObjects([note stringValue], text);
    XCTAssertTrue(NSContainsRect([view bounds], NSMakeRect(0, NSMinY([note frame]), 1, NSHeight([note frame]))));
    XCTAssertGreaterThanOrEqual(NSWidth([note frame]), [[note cell] cellSize].width);
    for (NSView *sibling in [view subviews])
        XCTAssertTrue(sibling == note || !NSIntersectsRect([sibling frame], [note frame]), @"%@", sibling);
}

- (void) testSendTextKeepsUnsetAndBlankTextApart
{
    NSString *blankNote = @"With no text, this sends a blank line.";
    id action = [self newObjectOfClass:@"Action_WorldSend"];
    XCTAssertEqualObjects([action valueForKey:@"rdString"], @"");
    NSView *view = [action actionConfigurationView];
    NSTextField *field = [action valueForKey:@"rdActualText"];
    NSTextField *note = [action valueForKey:@"rdBlankTextNote"];
    [self checkNote:note in:view says:blankNote];
    [self type:@"look" in:field of:action];
    XCTAssertTrue([note isHidden]);
    XCTAssertEqualObjects([action valueForKey:@"rdString"], @"look");
    [self type:@"" in:field of:action];
    XCTAssertFalse([note isHidden]);
    XCTAssertEqualObjects([[self roundTrip:action] valueForKey:@"rdString"], @"");

    // An older saved action with no text sends nothing, and tabbing through
    // the field mustn't make it start sending blank lines.
    id saved = [self savedActionWithoutText:@"Action_WorldSend"];
    view = [saved actionConfigurationView];
    field = [saved valueForKey:@"rdActualText"];
    note = [saved valueForKey:@"rdBlankTextNote"];
    [self checkNote:note in:view says:@"No text is set, so this action sends nothing."];
    [self endEditing:field of:saved];
    XCTAssertNil([saved valueForKey:@"rdString"]);
    XCTAssertNil([[self roundTrip:saved] valueForKey:@"rdString"]);
    [self type:@"x" in:field of:saved];
    [self type:@"" in:field of:saved];
    XCTAssertEqualObjects([saved valueForKey:@"rdString"], @"");
    [self checkNote:note in:view says:blankNote];
}

- (void) testCopyOrMoveToSpawnEditorKeepsUnsetAndBlankDestinationsApart
{
    for (id action in @[[self newObjectOfClass:@"Action_TextSpawn"], [self savedActionWithoutText:@"Action_TextSpawn"]]) {
        NSView *view = [action actionConfigurationView];
        NSTextField *field = [action valueForKey:@"rdSpawnPathField"];
        NSTextField *note = [action valueForKey:@"rdDestinationNote"];
        [self checkNote:note in:view says:@"No destination is set, so this action does nothing."];
        [self endEditing:field of:action];
        XCTAssertNil([action valueForKey:@"rdSpawnPath"]);
        XCTAssertNil([[self roundTrip:action] valueForKey:@"rdSpawnPath"]);

        [self type:@"Loot" in:field of:action];
        XCTAssertTrue([note isHidden]);
        [self type:@"" in:field of:action];
        XCTAssertEqualObjects([action valueForKey:@"rdSpawnPath"], @"");
        [self checkNote:note in:view says:@"An empty destination is the world's main spawn."];
    }
}

- (void) testToolbarAndMenuCommandsReleaseTheirStates
{
    // #131
    RDAtlantisMainController *controller = [RDAtlantisMainController controller];
    StateMarkingToolbarOption *option = [[[StateMarkingToolbarOption alloc] init] autorelease];
    StateMarkingMenuEvent *event = [[[StateMarkingMenuEvent alloc] init] autorelease];
    NSMutableDictionary *options = [controller valueForKey:@"rdToolbarOptions"];
    [options setObject:option forKey:@"stateMarking"];
    liveEventStates = 0;
    @autoreleasepool {
        NSToolbar *toolbar = [[[NSToolbar alloc] initWithIdentifier:@"stateMarkingToolbar"] autorelease];
        NSToolbarItem *item = [[[NSToolbarItem alloc] initWithItemIdentifier:@"stateMarking"] autorelease];
        [item setLabel:@"State marking"];
        NSMenuItem *menuItem = [[[NSMenuItem alloc] init] autorelease];
        [menuItem setRepresentedObject:event];
        for (int count = 0; count < 5; count++) {
            XCTAssertTrue([(id <NSToolbarItemValidation>)controller validateToolbarItem:item]);
            [controller toolbarItemClicked:item];
            XCTAssertNotNil([controller toolbar:toolbar itemForItemIdentifier:@"stateMarking" willBeInsertedIntoToolbar:YES]);
            [controller executeMenuItem:menuItem];
        }
    }
    [options removeObjectForKey:@"stateMarking"];
    XCTAssertEqual(option.calls, (NSUInteger)15);
    XCTAssertEqual(event.calls, (NSUInteger)5);
    XCTAssertEqual(liveEventStates, (NSInteger)0);
}

- (void) testScriptRegisteredEventsWarnOnceAboutExpandedVariables
{
    // #24: expansion still runs, but the first use explains the risk.
    EventSystemTestWorld *world = [self world];
    AtlantisState *state = [self stateForWorld:world line:@"a line\n" cause:@"line"];
    ScriptEventAction *expanding = [[[ScriptEventAction alloc] initForLine:@"line" withLanguage:@"JavaScript" inWorld:nil
        withFunction:@"var issue24 = \"%{event.line}\";" withInterval:0 repeatCount:-1] autorelease];
    ScriptEventAction *plain = [[[ScriptEventAction alloc] initForLine:@"line" withLanguage:@"JavaScript" inWorld:nil
        withFunction:@"var issue24plain = AtlantisState[\"event.line\"];" withInterval:0 repeatCount:-1] autorelease];

    world.statusMessages = [NSMutableArray array];
    [plain executeForState:state];
    [expanding executeForState:state];
    [expanding executeForState:state];
    XCTAssertEqual([world.statusMessages count], (NSUInteger)1, @"%@", world.statusMessages);
    NSString *message = [world.statusMessages firstObject];
    XCTAssertTrue([message containsString:@"The script \"var issue24 = \"%{event.line}\";\" uses %{...} variables."], @"%@", message);
    XCTAssertTrue([message containsString:@"AtlantisState[\"regexp.1\"]"], @"%@", message);
    world.statusMessages = nil;
}

- (void) testScriptWarningShortensLongSource
{
    XCTAssertFalse([ScriptingDispatch sourceExpandsVariables:nil], @"an action with no source has nothing to expand");
    NSString *source = [[@"" stringByPaddingToLength:80 withString:@"x" startingAtIndex:0] stringByAppendingString:@"%{event.line}"];
    NSString *message = [ScriptingDispatch expansionWarningForSource:[@"a\nb" stringByAppendingString:source]];
    XCTAssertTrue([message hasPrefix:@"The script \"a b"], @"%@", message);
    XCTAssertTrue([message containsString:@"x…\" uses"], @"%@", message);
}

- (void) testCopyOrMoveToSpawnWithoutADestinationWarnsOnce
{
    EventSystemTestWorld *world = [self world];
    AtlantisState *state = [self stateForWorld:world line:@"a line\n" cause:@"line"];
    for (BaseAction *action in @[[self newObjectOfClass:@"Action_TextSpawn"], [self savedActionWithoutText:@"Action_TextSpawn"]]) {
        world.statusMessages = [NSMutableArray array];
        [action executeForState:state];
        [action executeForState:state];
        XCTAssertEqual([world.statusMessages count], (NSUInteger)1, @"%@", world.statusMessages);
        XCTAssertTrue([[world.statusMessages firstObject] containsString:@"no destination"], @"%@", world.statusMessages);
        XCTAssertEqualObjects([[state stringData] attributesAtIndex:0 effectiveRange:NULL], @{});
    }
    world.statusMessages = nil;
}

- (void) testSendTextSplitCheckboxShowsAndChangesTheAction
{
    // Actions saved before the setting existed split.
    BaseAction *older = [self savedActionWithoutText:@"Action_WorldSend"];
    BaseAction *fresh = [self newObjectOfClass:@"Action_WorldSend"];
    for (BaseAction *action in @[ older, fresh ]) {
        BOOL splits = action == older;
        XCTAssertEqual([[action valueForKey:@"rdSplitLines"] boolValue], splits);
        [action actionConfigurationView];
        NSButton *toggle = [action valueForKey:@"rdSplitLineToggle"];
        XCTAssertNotNil(toggle);
        XCTAssertEqual(toggle.state, splits ? NSControlStateValueOn : NSControlStateValueOff);
        [toggle performClick:nil];
        XCTAssertEqual([[action valueForKey:@"rdSplitLines"] boolValue], !splits);
        XCTAssertEqual([[[self roundTrip:action] valueForKey:@"rdSplitLines"] boolValue], !splits);
    }
}

- (void) testOpenLogForSpawnCheckboxControlsTheSpawn
{
    BaseAction *action = [self newObjectOfClass:@"Action_OpenLog"];
    NSView *view = [action actionConfigurationView];
    NSWindow *window = [[[NSWindow alloc] initWithContentRect:view.frame styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO] autorelease];
    window.releasedWhenClosed = NO;
    [window.contentView addSubview:view];
    NSButton *toggle = [action valueForKey:@"rdSpawnEnabled"];
    NSTextField *field = [action valueForKey:@"rdSpawnTextfield"];

    // Type with a real field editor, and click the checkbox while it's active.
    [toggle performClick:nil];
    XCTAssertTrue([window makeFirstResponder:field]);
    [[field currentEditor] insertText:@"Elsewhere"];
    [toggle performClick:nil];
    XCTAssertFalse([field isEnabled]);
    [window makeFirstResponder:nil];
    XCTAssertEqual([[action valueForKey:@"rdSpawnPath"] length], (NSUInteger)0, @"#94: unchecked means the whole world");
    XCTAssertNil([[self roundTrip:action] valueForKey:@"rdSpawnPath"]);

    // Checking it again uses the path still in the field.
    XCTAssertEqualObjects([field stringValue], @"Elsewhere");
    [toggle performClick:nil];
    XCTAssertEqualObjects([action valueForKey:@"rdSpawnPath"], @"Elsewhere");
    XCTAssertEqualObjects([[self roundTrip:action] valueForKey:@"rdSpawnPath"], @"Elsewhere");
    [window close];
}

@end
