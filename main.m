//
//  main.m
//  Atlantis
//
//  Created by Rachel Blackman on 2/8/06.
//  Copyright Riverdark Studios 2006. All rights reserved.
//

#import <Cocoa/Cocoa.h>
#import "Core/AtlantisProfile.h"

int main(int argc, char *argv[])
{
    @autoreleasepool {
        NSError *error = nil;
        NSProcessInfo *process = [NSProcessInfo processInfo];
        if (!RDConfigureAtlantisProfile(process.arguments, &error) ||
            !RDAtlantisCheckTestIsolation(process.environment, [[NSBundle mainBundle] bundleIdentifier], &error)) {
            fprintf(stderr, "Atlantis: %s\n", error.localizedDescription.UTF8String);
            return EXIT_FAILURE;
        }
    }

    int result = NSApplicationMain(argc,  (const char **) argv);
    
    return result;
}
