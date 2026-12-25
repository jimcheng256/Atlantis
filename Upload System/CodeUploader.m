//
//  CodeUploader.m
//  Atlantis
//
//  Created by Rachel Blackman on 5/21/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import "CodeUploader.h"
#import "RDAtlantisWorldInstance.h"

@implementation CodeUploader

+ (NSString *) uploaderName
{
    return @"Formatted Code";
}


- (void) fireTimer
{
    if (!_rdFile)
        return;

    char lineBuffer[16000];
    
    memset(lineBuffer,0,16000);
    
    BOOL done = NO;
    BOOL fileDone = NO;
    
    NSMutableString *outputString = [[self prefix] mutableCopy];
    
    
    while (!done) {
        if ([self readLine:lineBuffer size:15999]) {
            size_t length = strlen(lineBuffer);
            while (length > 0 && (lineBuffer[length - 1] == '\n' || lineBuffer[length - 1] == '\r')) {
                lineBuffer[--length] = '\0';
            }

            if (length == 1 && lineBuffer[0] == '-') {
                done = YES;
            }
            else if (lineBuffer[0] != '#') {
                char *ptr = &lineBuffer[0];
                
                while (isascii((unsigned char)*ptr) && isspace((unsigned char)*ptr))
                    ptr++;
                
                [outputString appendString:[self stringFromLine:ptr]];
            }
        }
        else {
            done = YES;
            fileDone = YES;
        }
    }
    [outputString appendString:[self suffix]];
    
    [[self world] sendString:outputString];
    [outputString release];
    
    if (fileDone) {
        [self finishUpload];
    }
}

@end
