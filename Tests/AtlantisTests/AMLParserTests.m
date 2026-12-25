// Focused tests for the AML parser and serializer in
// Extensions/NSAttributedStringAdditions.m, as documented in
// Documentation/Developers/AML.md.

#import <XCTest/XCTest.h>
#import "RDAtlantisWorldInstance.h"
#import "RDAtlantisWorldPreferences.h"
#import "NSAttributedStringAdditions.h"
#import "NSColorAdditions.h"

@interface AMLParserTestWorld : RDAtlantisWorldInstance
@end

@implementation AMLParserTestWorld
- (void) closeAndRemove {}
@end

@interface AMLParserTests : XCTestCase
@end

@implementation AMLParserTests

#pragma mark Helpers

- (RDAtlantisWorldInstance *) world
{
    // One world for the whole class, never released, as in EventSystemTests.
    static AMLParserTestWorld *world;
    if (!world) {
        RDAtlantisWorldPreferences *prefs = [[RDAtlantisWorldPreferences alloc] init];
        world = [[AMLParserTestWorld alloc] initWithWorld:prefs forCharacter:nil withBasePath:@"AML Parser Test World"];
        [prefs release];
    }
    return world;
}

- (NSFont *) baseFont
{
    return [NSFont userFixedPitchFontOfSize:12.0];
}

// Parses AML, failing the test instead of crashing when the parser throws.
- (NSAttributedString *) parse:(NSString *)aml
{
    return [self parse:aml background:nil];
}

- (NSAttributedString *) parse:(NSString *)aml background:(NSColor *)background
{
    NSAttributedString *result = nil;
    @try {
        result = [[[NSAttributedString alloc] initWithAML:aml forWorld:[self world] withFont:[self baseFont]
                                            withDefaultFG:[NSColor textColor] withDefaultBG:background] autorelease];
    }
    @catch (NSException *exception) {
        XCTFail(@"parsing %@ threw %@: %@", aml, [exception name], [exception reason]);
    }
    return result;
}

- (NSColor *) palette:(NSUInteger)index
{
    return [[[self world] preferenceForKey:@"atlantis.colors.ansi"] objectAtIndex:index];
}

- (NSColor *) foreground:(NSAttributedString *)string at:(NSUInteger)index
{
    return [string attribute:NSForegroundColorAttributeName atIndex:index effectiveRange:NULL];
}

- (NSColor *) background:(NSAttributedString *)string at:(NSUInteger)index
{
    return [string attribute:NSBackgroundColorAttributeName atIndex:index effectiveRange:NULL];
}

- (BOOL) isBold:(NSAttributedString *)string at:(NSUInteger)index
{
    NSFont *font = [string attribute:NSFontAttributeName atIndex:index effectiveRange:NULL];
    return ([[NSFontManager sharedFontManager] traitsOfFont:font] & NSBoldFontMask) != 0;
}

#pragma mark Unterminated tags (#20)

- (void) testUnterminatedTagIsKeptAsText
{
    XCTAssertEqualObjects([[self parse:@"hello <b"] string], @"hello <b");
    XCTAssertEqualObjects([[self parse:@"<"] string], @"<");
    XCTAssertEqualObjects([[self parse:@"a < b"] string], @"a < b");
    XCTAssertEqualObjects([[self parse:@"<b>bold</b> then <i"] string], @"bold then <i");
}

- (void) testUnterminatedTagTextDecodesEntitiesLikeOtherText
{
    XCTAssertEqualObjects([[self parse:@"x <i &amp; &lt;y&gt;"] string], @"x <i & <y>");
}

- (void) testUnterminatedTagTextKeepsTheCurrentFormatting
{
    NSAttributedString *result = [self parse:@"plain <b>bold <i"];
    XCTAssertEqualObjects([result string], @"plain bold <i");
    XCTAssertFalse([self isBold:result at:0]);
    XCTAssertTrue([self isBold:result at:[@"plain " length]]);
    XCTAssertTrue([self isBold:result at:[@"plain bold " length]], @"the unterminated tag is shown in the current style");
}

#pragma mark Color tag arguments (#40)

- (void) testColorTagsWithoutAnArgumentAreIgnored
{
    NSAttributedString *result = [self parse:@"<ansi 1>a<ansi>b</ansi>c<ansi_bg>d</ansi_bg>e<color>f</color>g<bg>h</bg>i"];
    XCTAssertEqualObjects([result string], @"abcdefghi");
    for (NSUInteger index = 0; index < [result length]; index++) {
        XCTAssertEqualObjects([self foreground:result at:index], [self palette:1], @"index %lu", (unsigned long)index);
        XCTAssertNil([self background:result at:index], @"index %lu", (unsigned long)index);
    }
}

- (void) testColorRestoreWithoutAPaletteColorUsesTheDefaultTextColor
{
    for (NSString *prefix in @[@"", @"<ansi -1>", @"<ansi 16>", @"<ansi -5>"]) {
        NSString *aml = [NSString stringWithFormat:@"%@<color #FF0000><color -1>x", prefix];
        NSAttributedString *result = [self parse:aml];
        XCTAssertEqualObjects([result string], @"x", @"%@", aml);
        XCTAssertEqualObjects([self foreground:result at:0], [NSColor textColor], @"%@", aml);
    }

    NSAttributedString *restored = [self parse:@"<ansi 3><color #FF0000><color -1>x"];
    XCTAssertEqualObjects([self foreground:restored at:0], [self palette:3]);
}

- (void) testBackgroundRestoreWithoutAPaletteColorUsesTheDefaultBackground
{
    NSColor *background = [NSColor blackColor];
    for (NSString *prefix in @[@"", @"<ansi_bg -1>", @"<ansi_bg 16>", @"<ansi_bg -5>"]) {
        NSString *aml = [NSString stringWithFormat:@"%@<bg #FF0000><bg -1>x", prefix];
        NSAttributedString *result = [self parse:aml background:background];
        XCTAssertEqualObjects([result string], @"x", @"%@", aml);
        XCTAssertEqualObjects([self background:result at:0], background, @"%@", aml);
    }

    NSAttributedString *restored = [self parse:@"<ansi_bg 4><bg #FF0000><bg -1>x" background:background];
    XCTAssertEqualObjects([self background:restored at:0], [self palette:4]);
}

- (void) testShortColorCodesAreIgnored
{
    NSAttributedString *result = [self parse:@"<color #fff>a<bg fff>b<color  #FF0000>c<color #>d<bg >e"];
    XCTAssertEqualObjects([result string], @"abcde");
    for (NSUInteger index = 0; index < [result length]; index++) {
        XCTAssertEqualObjects([self foreground:result at:index], [NSColor textColor], @"index %lu", (unsigned long)index);
        XCTAssertNil([self background:result at:index], @"index %lu", (unsigned long)index);
    }
}

- (void) testWebCodeNeedsSixCharacters
{
    for (NSString *code in @[@"", @"#", @"fff", @"#fff", @"#12345", @"12345"]) {
        NSColor *color = nil;
        @try {
            color = [NSColor colorWithWebCode:code];
        }
        @catch (NSException *exception) {
            XCTFail(@"colorWithWebCode:%@ threw %@", code, [exception name]);
        }
        XCTAssertNil(color, @"%@", code);
    }

    NSColor *expected = [NSColor colorWithCalibratedRed:0xA0 / 255.0f green:0xB1 / 255.0f blue:0xC2 / 255.0f alpha:1.0f];
    XCTAssertEqualObjects([NSColor colorWithWebCode:@"#a0b1c2"], expected);
    XCTAssertEqualObjects([NSColor colorWithWebCode:@"A0B1C2"], expected);
}

#pragma mark Serializer style flags (#41)

- (void) testTextWithoutAFontSerializesAsPlain
{
    NSAttributedString *plain = [[[NSAttributedString alloc] initWithString:@"nofont"] autorelease];
    XCTAssertEqualObjects([plain stringAsAML], @"nofont");
}

- (void) testTextWithoutAFontEndsTheStylesBeforeIt
{
    NSFontManager *fonts = [NSFontManager sharedFontManager];
    NSFont *boldItalic = [fonts convertFont:[fonts convertFont:[self baseFont] toHaveTrait:NSBoldFontMask]
                                toHaveTrait:NSItalicFontMask];
    NSMutableAttributedString *string = [[[NSMutableAttributedString alloc] init] autorelease];
    [string appendAttributedString:[[[NSAttributedString alloc] initWithString:@"styled"
        attributes:@{NSFontAttributeName: boldItalic}] autorelease]];
    [string appendAttributedString:[[[NSAttributedString alloc] initWithString:@"plain"] autorelease]];

    XCTAssertEqualObjects([string stringAsAML], @"<i><b>styled</i></b>plain");
}

#pragma mark Round trip (#42)

- (void) testTooltipsAndCarriageReturnsSurviveARoundTrip
{
    NSArray *tooltips = @[@"tip <x> & y", @"\"quoted\" isn't &lt; <b>", @"plain"];
    NSDictionary *attributes = @{NSFontAttributeName: [self baseFont], @"RDTooltips": tooltips, @"RDLineClass": @"loot"};
    NSString *text = @"one\rtwo & <three>\r\rfour &lt; 'five'\n";
    NSAttributedString *line = [[[NSAttributedString alloc] initWithString:text attributes:attributes] autorelease];

    NSString *aml = [line stringAsAML];
    XCTAssertTrue([aml hasPrefix:@"<class loot><tooltip tip &lt;x&gt; &amp; y><tooltip &quot;quoted&quot;"], @"%@", aml);
    XCTAssertTrue([aml containsString:@"one<BR/>two"], @"%@", aml);

    NSAttributedString *parsed = [self parse:aml];
    XCTAssertEqualObjects([parsed string], text);
    XCTAssertEqualObjects([parsed attribute:@"RDTooltips" atIndex:0 effectiveRange:NULL], tooltips);
    XCTAssertEqualObjects([parsed stringAsAML], aml);
}

- (void) testCarriageReturnTagKeepsTheCurrentFormatting
{
    NSAttributedString *result = [self parse:@"<ansi 2>one<br/>two</br>three<br>"];
    XCTAssertEqualObjects([result string], @"one\rtwothree", @"only <br/> is a carriage return");
    XCTAssertEqualObjects([self foreground:result at:3], [self palette:2]);
}

#pragma mark Missing default text color (#91)

- (void) testMissingDefaultTextColorFallsBackToTheWorldsGray
{
    NSColor *gray = [NSColor colorWithCalibratedRed:0.8f green:0.8f blue:0.8f alpha:1.0f];
    NSAttributedString *result = nil;
    @try {
        result = [[[NSAttributedString alloc] initWithAML:@"plain <ansi 2>green<ansi -1> back" forWorld:[self world]
                                                 withFont:[self baseFont] withDefaultFG:nil withDefaultBG:nil] autorelease];
    }
    @catch (NSException *exception) {
        XCTFail(@"parsing without a default color threw %@: %@", [exception name], [exception reason]);
    }

    XCTAssertEqualObjects([result string], @"plain green back");
    XCTAssertEqualObjects([self foreground:result at:0], gray);
    XCTAssertEqualObjects([self foreground:result at:[@"plain " length]], [self palette:2]);
    XCTAssertEqualObjects([self foreground:result at:[@"plain green " length]], gray);
}

@end
