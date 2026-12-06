//
//  RDURLShortener.h
//  Atlantis
//
//  Shared TinyURL client for the outgoing URL filter, the input view's
//  Shrink URL menu item and the Shrink URL action.
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Seconds to wait for TinyURL before giving up.
extern const NSTimeInterval RDURLShortenerTimeout;

/// Returns a TinyURL address for `url`, or nil if the request fails, times
/// out, or the reply is not a 200 response whose body is an
/// `https://tinyurl.com/` URL. Blocks the calling thread until then.
NSString *_Nullable RDShortenURL(NSString *url);

/// As RDShortenURL, using `session` and `timeout`. Tests pass a session
/// with a stub protocol.
NSString *_Nullable RDShortenURLUsingSession(NSString *url, NSURLSession *session, NSTimeInterval timeout);

NS_ASSUME_NONNULL_END
