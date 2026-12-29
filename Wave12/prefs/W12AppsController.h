#import <UIKit/UIKit.h>

@interface W12AppsController : UITableViewController
- (instancetype)initWithSelected:(NSArray *)selected done:(void (^)(NSArray *))changed;
@end
