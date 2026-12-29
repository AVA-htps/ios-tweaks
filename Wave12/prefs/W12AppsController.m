#import "W12AppsController.h"

@interface LSApplicationProxy : NSObject
@property (nonatomic, readonly) NSString *applicationIdentifier;
@property (nonatomic, readonly) NSString *localizedName;
@property (nonatomic, readonly) NSString *applicationType;
@end
@interface LSApplicationWorkspace : NSObject
+ (instancetype)defaultWorkspace;
- (NSArray<LSApplicationProxy *> *)allApplications;
@end

@implementation W12AppsController {
    NSArray<LSApplicationProxy *> *_apps;
    NSMutableSet *_selected;
    void (^_changed)(NSArray *);
}

- (instancetype)initWithSelected:(NSArray *)selected done:(void (^)(NSArray *))changed {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _selected = [NSMutableSet setWithArray:selected];
        _changed = [changed copy];
        self.title = @"Програми";
        // Only installed (App Store / sideloaded) apps: those are what the tweak supports.
        NSMutableArray *apps = [NSMutableArray array];
        for (LSApplicationProxy *app in [[NSClassFromString(@"LSApplicationWorkspace") defaultWorkspace] allApplications]) {
            if ([app.applicationType isEqualToString:@"User"] && app.localizedName) [apps addObject:app];
        }
        _apps = [apps sortedArrayUsingComparator:^NSComparisonResult(LSApplicationProxy *a, LSApplicationProxy *b) {
            return [a.localizedName localizedCaseInsensitiveCompare:b.localizedName];
        }];
    }
    return self;
}

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section { return _apps.count; }

- (NSString *)tableView:(UITableView *)table titleForFooterInSection:(NSInteger)section {
    return @"Після вибору повністю закрий програму та відкрий знову.";
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell = [table dequeueReusableCellWithIdentifier:@"app"]
        ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"app"];
    LSApplicationProxy *app = _apps[path.row];
    cell.textLabel.text = app.localizedName;
    cell.detailTextLabel.text = app.applicationIdentifier;
    cell.accessoryType = [_selected containsObject:app.applicationIdentifier]
        ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    NSString *identifier = _apps[path.row].applicationIdentifier;
    if ([_selected containsObject:identifier]) [_selected removeObject:identifier];
    else [_selected addObject:identifier];
    [table reloadRowsAtIndexPaths:@[path] withRowAnimation:UITableViewRowAnimationNone];
    _changed(_selected.allObjects);
}
@end
