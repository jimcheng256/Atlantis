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
    
    if (fgets(&lineBuffer[0],15999,_rdFile)) {
        NSString *tempString = [NSString stringWithFormat:@"%@%s%@", [self prefix], lineBuffer, [self suffix]];
        
        [[self world] sendString:tempString];
    }
    else {
        [self finishUpload];
    }
}

@end
