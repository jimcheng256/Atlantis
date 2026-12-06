//
//  RDURLShortener.m
//  Atlantis
//

#import "RDURLShortener.h"

const NSTimeInterval RDURLShortenerTimeout = 5.0;

static NSURL *RDTinyURLRequestURL(NSString *url)
{
    // Escape the same delimiters as the original CFURL call, so TinyURL
    // receives the whole address as one query value.
    NSMutableCharacterSet *allowed = [[[NSCharacterSet URLQueryAllowedCharacterSet] mutableCopy] autorelease];
    [allowed removeCharactersInString:@":/?=&+#"];
    NSString *escaped = [url stringByAddingPercentEncodingWithAllowedCharacters:allowed];
    if (!escaped)
        return nil;

    NSURLComponents *components = [NSURLComponents componentsWithString:@"https://tinyurl.com/api-create.php"];
    components.percentEncodedQuery = [@"url=" stringByAppendingString:escaped];
    return components.URL;
}

static NSString *RDValidTinyURL(NSData *data, NSURLResponse *response)
{
    if (![response isKindOfClass:[NSHTTPURLResponse class]] || [(NSHTTPURLResponse *)response statusCode] != 200)
        return nil;

    NSString *body = [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease];
    body = [body stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (![body hasPrefix:@"https://tinyurl.com/"] || [body length] <= [@"https://tinyurl.com/" length])
        return nil;
    if ([body rangeOfCharacterFromSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].length)
        return nil;

    NSURL *parsed = [NSURL URLWithString:body];
    if (![[parsed scheme] isEqualToString:@"https"] || ![[parsed host] isEqualToString:@"tinyurl.com"])
        return nil;
    return body;
}

NSString *RDShortenURLUsingSession(NSString *url, NSURLSession *session, NSTimeInterval timeout)
{
    NSURL *requestURL = RDTinyURLRequestURL(url);
    if (!requestURL)
        return nil;

    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:requestURL
        cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:timeout];
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    __block NSString *result = nil;
    NSURLSessionDataTask *task = [session dataTaskWithRequest:request
        completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
            if (!error)
                result = [RDValidTinyURL(data, response) copy];
            dispatch_semaphore_signal(done);
        }];
    [task resume];

    // The request's own timeout normally ends the task. The extra second
    // covers a session that never calls back.
    if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, (int64_t)((timeout + 1.0) * NSEC_PER_SEC)))) {
        [task cancel];
        dispatch_semaphore_wait(done, DISPATCH_TIME_FOREVER);
    }
    dispatch_release(done);
    return [result autorelease];
}

NSString *RDShortenURL(NSString *url)
{
    static NSURLSession *session;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSURLSessionConfiguration *configuration = [NSURLSessionConfiguration ephemeralSessionConfiguration];
        configuration.timeoutIntervalForRequest = RDURLShortenerTimeout;
        configuration.timeoutIntervalForResource = RDURLShortenerTimeout;
        session = [[NSURLSession sessionWithConfiguration:configuration] retain];
    });
    return RDShortenURLUsingSession(url, session, RDURLShortenerTimeout);
}
