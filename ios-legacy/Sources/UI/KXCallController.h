#import <UIKit/UIKit.h>

// The incoming call screen: who calls, "Отклонить", and why kx7 for iOS 6 cannot answer.
@interface KXCallController : UIViewController
- (instancetype)initWithPeer:(NSString *)peer callId:(int64_t)callId;
@property (nonatomic, readonly) int64_t callId;
@end
