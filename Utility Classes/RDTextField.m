//
//  RDTextField.m
//  Atlantis
//
//  Created by Rachel Blackman on 7/28/06.
//  Copyright 2006 Riverdark Studios. All rights reserved.
//

#import "RDTextField.h"

@implementation RDTextField

- (id) initWithFrame:(NSRect) frame
{
    self = [super initWithFrame:frame];
    if (self) {
        _rdOnlyEnterCommits = NO;
    }
    return self;
}

- (void) setRequireEnterCommit:(BOOL) enterCommit
{
    _rdOnlyEnterCommits = enterCommit;
}

- (BOOL) requireEnterCommit
{
    return _rdOnlyEnterCommits;
}

@end
