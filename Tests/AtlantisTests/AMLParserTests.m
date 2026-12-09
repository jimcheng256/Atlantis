// Focused tests for the AML parser and serializer in
// Extensions/NSAttributedStringAdditions.m, as documented in
// Documentation/Developers/AML.md.

#import <XCTest/XCTest.h>
#import "RDAtlantisWorldInstance.h"
#import "RDAtlantisWorldPreferences.h"
#import "NSAttributedStringAdditions.h"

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
    NSAttributedString *result = nil;
    @try {
        result = [[[NSAttributedString alloc] initWithAML:aml forWorld:[self world] withFont:[self baseFont]
                                            withDefaultFG:[NSColor textColor] withDefaultBG:nil] autorelease];
    }
    @catch (NSException *exception) {
        XCTFail(@"parsing %@ threw %@: %@", aml, [exception name], [exception reason]);
    }
    return result;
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

@end
