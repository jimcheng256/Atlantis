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
#import "BaseCondition.h"
#import "BaseAction.h"
#import "ConditionClasses.h"
#import "ActionClasses.h"
#import "RDStringPattern.h"
#import "NSStringExtensions.h"

@interface NSObject (EventSystemTestsConfiguration)
- (void) newConditionPicked:(BaseCondition *)condition context:(void *)context;
@end

@interface EventSystemTestWorld : RDAtlantisWorldInstance
@property (nonatomic, retain) NSMutableArray *statusMessages;
@end

@implementation EventSystemTestWorld
- (void) closeAndRemove {}
- (void) handleStatusOutput:(NSString *)string onSpawn:(RDAtlantisSpawn *)spawn
{
    [self.statusMessages addObject:string];
    [super handleStatusOutput:string onSpawn:spawn];
}
@end

/// Archives the keys Action_Substitute wrote before #82 was fixed, when its
/// replacement was never set.
@interface UnsetSubstituteArchive : NSObject <NSCoding>
@end

@implementation UnsetSubstituteArchive
- (id) initWithCoder:(NSCoder *)coder { return [self init]; }
- (void) encodeWithCoder:(NSCoder *)coder
{
    [coder encodeObject:nil forKey:@"action.substitution"];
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

- (id) newObjectOfClass:(NSString *)name fromEditor:(BOOL)fromEditor
{
    Class cls = NSClassFromString(name);
    XCTAssertNotNil(cls, @"%@ is missing", name);
    // The editors create conditions and actions with class_createInstance,
    // which skips -init (#12).
    return fromEditor ? [class_createInstance(cls, 0) autorelease] : [[[cls alloc] init] autorelease];
}

- (BaseCondition *) patternCondition:(NSString *)pattern type:(int)type
{
    BaseCondition *condition = [self newObjectOfClass:@"Condition_StringMatch" fromEditor:NO];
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

- (void) testEditorCreatedClassesLoadConfigurationAndArchive
{
    NSArray *conditions = [[[RDAtlantisMainController controller] eventConditions] conditions];
    NSArray *actions = [self registeredActionClasses];
    XCTAssertEqual([conditions count], (NSUInteger)24);
    XCTAssertEqual([actions count], (NSUInteger)54);

    for (Class cls in [conditions arrayByAddingObjectsFromArray:actions]) {
        id object = [class_createInstance(cls, 0) autorelease];
        BOOL isCondition = [object isKindOfClass:[BaseCondition class]];
        XCTAssertNoThrow(isCondition ? [object conditionConfigurationView] : [object actionConfigurationView], @"%@", cls);
        id restored = nil;
        XCTAssertNoThrow(restored = [self roundTrip:object], @"%@", cls);
        XCTAssertEqualObjects([restored class], cls);
    }
}

- (void) testEditorCreatedObjectsLoseInitDefaults
{
    // #12: these values differ between -init and the editor's creation path.
    XCTAssertEqualObjects([[self newObjectOfClass:@"Condition_Timer" fromEditor:NO] valueForKey:@"rdInterval"], @60);
    XCTAssertEqualObjects([[self newObjectOfClass:@"Condition_Timer" fromEditor:YES] valueForKey:@"rdInterval"], @0);
    for (NSString *name in @[@"Condition_WorldIdle", @"Condition_ComputerIdle"]) {
        XCTAssertEqualObjects([[self newObjectOfClass:name fromEditor:NO] valueForKey:@"rdInterval"], @600, @"%@", name);
        XCTAssertEqualObjects([[self newObjectOfClass:name fromEditor:YES] valueForKey:@"rdInterval"], @0, @"%@", name);
    }
    XCTAssertEqualObjects([[self newObjectOfClass:@"Action_TextSpawn" fromEditor:NO] valueForKey:@"rdCopyText"], @YES);
    XCTAssertEqualObjects([[self newObjectOfClass:@"Action_TextSpawn" fromEditor:YES] valueForKey:@"rdCopyText"], @NO);
    XCTAssertEqualObjects([[self newObjectOfClass:@"Action_OpenLog" fromEditor:NO] valueForKey:@"rdLogType"], @"Text");
    XCTAssertNil([[self newObjectOfClass:@"Action_OpenLog" fromEditor:YES] valueForKey:@"rdLogType"]);
    XCTAssertNotNil([[self newObjectOfClass:@"Condition_Negate" fromEditor:NO] valueForKey:@"rdChildCondition"]);
    XCTAssertNil([[self newObjectOfClass:@"Condition_Negate" fromEditor:YES] valueForKey:@"rdChildCondition"]);
    XCTAssertNotNil([[self newObjectOfClass:@"Condition_CollectedConditions" fromEditor:NO] valueForKey:@"rdConditions"]);
    XCTAssertNil([[self newObjectOfClass:@"Condition_CollectedConditions" fromEditor:YES] valueForKey:@"rdConditions"]);
}

- (void) testConfigurationViewsRestoreSomeDefaults
{
    for (NSString *name in @[@"Action_ClearSpawn", @"Action_StatusSend"]) {
        BaseAction *action = [self newObjectOfClass:name fromEditor:YES];
        [action actionConfigurationView];
        XCTAssertEqualObjects([action valueForKey:@"rdTarget"], @"%{event.spawn}", @"%@", name);
    }
    BaseAction *script = [self newObjectOfClass:@"Action_PerlEval" fromEditor:YES];
    [script actionConfigurationView];
    XCTAssertEqualObjects([script valueForKey:@"rdLanguage"], @"Perl");
}

- (void) testEditorCreatedComplexConditionDiscardsChildrenUntilReloaded
{
    for (NSNumber *fromEditor in @[@NO, @YES]) {
        id group = [self newObjectOfClass:@"Condition_CollectedConditions" fromEditor:[fromEditor boolValue]];
        [group conditionConfigurationView];
        [group newConditionPicked:[self newObjectOfClass:@"Condition_HasWorld" fromEditor:NO] context:NULL];
        NSUInteger added = [[group valueForKey:@"rdConditions"] count];
        id restored = [self roundTrip:group];
        [restored newConditionPicked:[self newObjectOfClass:@"Condition_HasWorld" fromEditor:NO] context:NULL];
        NSUInteger afterReload = [[restored valueForKey:@"rdConditions"] count];
        if ([fromEditor boolValue]) {
            XCTAssertEqual(added, (NSUInteger)0);
            XCTAssertEqual(afterReload, (NSUInteger)1);
        }
        else {
            XCTAssertEqual(added, (NSUInteger)1);
            XCTAssertEqual(afterReload, (NSUInteger)2);
        }
    }
}

#pragma mark Patterns

- (void) testPatternTypesAgainstLinesWithAndWithoutNewline
{
    RDAtlantisWorldInstance *world = [self world];
    struct { const char *pattern; int type; BOOL withNewline; BOOL withoutNewline; } cases[] = {
        { "hello world", RDPatternBeginsWith, YES, YES },
        { "Hello", RDPatternBeginsWith, NO, NO },
        { "hello world", RDPatternIs, NO, YES },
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
    for (NSNumber *fromEditor in @[@NO, @YES]) {
        BaseCondition *timer = [self newObjectOfClass:@"Condition_Timer" fromEditor:[fromEditor boolValue]];
        WorldEvent *event = [[[WorldEvent alloc] init] autorelease];
        [event eventSetEnabled:YES];
        [event eventAddCondition:timer];

        XCTAssertTrue([event shouldExecute:[self stateForWorld:world line:nil cause:@"timer"]]);
        [event executeForState:[self stateForWorld:world line:nil cause:@"timer"]];
        // An editor-created timer has a zero interval (#12), so it stays true.
        XCTAssertEqual([event shouldExecute:[self stateForWorld:world line:nil cause:@"timer"]], [fromEditor boolValue]);
        XCTAssertEqual([event shouldExecute:[self stateForWorld:world line:@"x\n" cause:@"line"]], [fromEditor boolValue]);
        // Outside a WorldEvent there's no last-run time, so it's false.
        XCTAssertFalse([timer isTrueForState:[self stateForWorld:world line:nil cause:@"timer"]]);
    }
}

- (void) testLogicConditions
{
    AtlantisState *state = [self stateForWorld:[self world] line:@"x\n" cause:@"line"];
    BaseCondition *negate = [self newObjectOfClass:@"Condition_Negate" fromEditor:NO];
    BaseCondition *child = [negate valueForKey:@"rdChildCondition"];
    XCTAssertEqual([negate isTrueForState:state], (BOOL)![child isTrueForState:state]);
    XCTAssertTrue([[self newObjectOfClass:@"Condition_Negate" fromEditor:YES] isTrueForState:state]);

    BaseCondition *group = [self newObjectOfClass:@"Condition_CollectedConditions" fromEditor:NO];
    XCTAssertFalse([group isTrueForState:state]);
    [group setValue:@YES forKey:@"rdConditionsAnded"];
    XCTAssertTrue([group isTrueForState:state]);

    BaseCondition *editorGroup = [self newObjectOfClass:@"Condition_CollectedConditions" fromEditor:YES];
    [editorGroup setValue:@YES forKey:@"rdConditionsAnded"];
    XCTAssertFalse([editorGroup isTrueForState:state]);
}

#pragma mark Variables

- (void) testVariableMatchIsFalseForUnsetNames
{
    AtlantisState *state = [self stateForWorld:[self world] line:@"x\n" cause:@"line"];
    BaseCondition *(^matcher)(NSString *) = ^BaseCondition *(NSString *name) {
        BaseCondition *condition = [self newObjectOfClass:@"Condition_VariableMatch" fromEditor:NO];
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

    // The parser doesn't reset its quote state, so after a quoted value the
    // next unquoted value runs to the end of the input.
    XCTAssertEqualObjects(options[@"v"], @"3 -quiet hi there");
    XCTAssertNil(options[@"quiet"]);
    XCTAssertNil(options[@"RDOptsMainData"]);
    NSDictionary *quoted = [@"-a \"x\" -b \"y\" text" optionsFromString];
    XCTAssertEqualObjects(quoted[@"b"], @"y");
    XCTAssertEqualObjects(quoted[@"RDOptsMainData"], @"text");
}

- (void) testVariableVisibilityWithinAnEvent
{
    RDAtlantisWorldInstance *world = [self world];
    RDAtlantisMainController *controller = [RDAtlantisMainController controller];
    NSString *tag = [[[NSUUID UUID] UUIDString] stringByReplacingOccurrencesOfString:@"-" withString:@""];
    NSString *global = [@"eventTestGlobal" stringByAppendingString:tag];
    NSString *perWorld = [@"eventTestWorld" stringByAppendingString:tag];
    BaseAction *(^set)(int, NSString *, NSString *) = ^BaseAction *(int scope, NSString *name, NSString *value) {
        BaseAction *action = [self newObjectOfClass:@"Action_SetTempVar" fromEditor:NO];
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
        BaseAction *action = [self newObjectOfClass:@"Action_SetTempVar" fromEditor:YES];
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
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:[[[UnsetSubstituteArchive alloc] init] autorelease]
                                        requiringSecureCoding:NO error:NULL];
    return [self unarchivedSubstitute:data];
}

- (id) unarchivedSubstitute:(NSData *)data
{
    NSKeyedUnarchiver *unarchiver = [[[NSKeyedUnarchiver alloc] initForReadingFromData:data error:NULL] autorelease];
    unarchiver.requiresSecureCoding = NO;
    [unarchiver setClass:NSClassFromString(@"Action_Substitute") forClassName:@"UnsetSubstituteArchive"];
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
    for (NSNumber *fromEditor in @[ @YES, @NO ]) {
        id action = [self newObjectOfClass:@"Action_Substitute" fromEditor:[fromEditor boolValue]];
        [action setValue:@1 forKey:@"rdRegister"];
        XCTAssertEqualObjects([self lineAfterSubstitute:action], @" waves\n");
        XCTAssertEqualObjects([self lineAfterSubstitute:[self roundTrip:action]], @" waves\n");
    }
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

    id action = [self newObjectOfClass:@"Action_Substitute" fromEditor:YES];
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

@end
