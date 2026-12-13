#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface AtlantisProfile : NSObject
@property (nonatomic, readonly, copy) NSString *directory;
@property (nonatomic, readonly, copy) NSString *suiteName;
@property (nonatomic, readonly, retain) NSUserDefaults *defaults;
- (instancetype)init NS_UNAVAILABLE;
- (nullable instancetype)initWithDirectory:(NSString *)directory error:(NSError **)error;
- (NSString *)storagePath:(NSString *)component;
@end

BOOL RDConfigureAtlantisProfile(NSArray<NSString *> *arguments, NSError **error);
NSUserDefaults *RDAtlantisDefaults(void);
NSString *RDAtlantisStoragePath(NSString *component);
NSString *RDAtlantisDefaultLogDirectory(void);
BOOL RDAtlantisHasProfile(void);

/// Returns NO when XCTest is hosting the app but its data isn't isolated, so a
/// test run can't open or save the regular worlds and preferences. A test host
/// needs --profile-directory, or both a staged bundle identifier and its own
/// home folder. Call this after RDConfigureAtlantisProfile.
BOOL RDAtlantisCheckTestIsolation(NSDictionary<NSString *, NSString *> *environment,
                                  NSString *_Nullable bundleIdentifier, NSError **error);

// Keyed archives in the profile use the classic NSCoding format. Secure coding
// is deliberately off: the archived classes do not adopt NSSecureCoding, and
// securing this format is a non-goal ahead of a planned format change. See
// Documentation/WarningResolutionWorkplan.md.

/// Returns the root object of keyed archive `data`, or nil when it cannot be
/// decoded or its root is not an instance of `expectedClass`. `source` names
/// the data in logged failures.
id _Nullable RDAtlantisDecodeArchive(NSData *data, Class expectedClass, NSString *source);

/// Returns the archive's root object, or nil when the file is missing, cannot
/// be decoded, or its root is not an instance of `expectedClass`. Failures
/// other than a missing file are logged.
id _Nullable RDAtlantisReadArchive(NSString *path, Class expectedClass);

/// Atomically writes `rootObject` as a keyed archive. Returns NO and logs the
/// error when encoding or writing fails, leaving any existing file in place.
BOOL RDAtlantisWriteArchive(id rootObject, NSString *path);

NS_ASSUME_NONNULL_END
