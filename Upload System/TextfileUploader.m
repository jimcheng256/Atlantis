//
//  TextfileUploader.m
//  Atlantis
//
//  Created by Rachel Blackman on 5/21/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import "TextfileUploader.h"
#import "RDAtlantisWorldInstance.h"

@implementation TextfileUploader

+ (NSString *) uploaderName
{
    return @"Textfile";
}


- (void) fireTimer
{
    if (!_rdFile)
        return;

    char lineBuffer[16000];
    
    memset(lineBuffer,0,16000);
    
    if ([self readLine:lineBuffer size:15999]) {
        NSString *tempString = [NSString stringWithFormat:@"%@%@%@", [self prefix], [self stringFromLine:lineBuffer], [self suffix]];
        
        [[self world] sendString:tempString];
    }
    else {
        [self finishUpload];
    }
}

@end
