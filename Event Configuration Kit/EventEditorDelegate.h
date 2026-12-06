#import <Cocoa/Cocoa.h>

@class BaseAction;
@class BaseCondition;

NS_ASSUME_NONNULL_BEGIN

NS_SWIFT_UI_ACTOR
@protocol EventEditorDelegate <NSObject>
- (void)addEvent;
- (NSArray *)actions;
- (NSArray *)conditions;
- (void)newActionPicked:(BaseAction *)action context:(void * _Nullable)context;
@optional
- (void)newConditionPicked:(BaseCondition *)condition context:(void * _Nullable)context;
@end

NS_ASSUME_NONNULL_END
