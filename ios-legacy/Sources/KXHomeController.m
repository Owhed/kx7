#import "KXHomeController.h"
#import "KXCredits.h"
#include <sys/sysctl.h>

typedef NS_ENUM(NSInteger, KXHomeSection) {
    KXHomeSectionDevice = 0,
    KXHomeSectionCredits,
    KXHomeSectionCount
};

static NSString *KXHardwareModel(void) {
    size_t size = 0;
    if (sysctlbyname("hw.machine", NULL, &size, NULL, 0) != 0 || size == 0) {
        return [[UIDevice currentDevice] model];
    }
    char *machine = malloc(size);
    NSString *result = nil;
    if (machine != NULL && sysctlbyname("hw.machine", machine, &size, NULL, 0) == 0) {
        result = [NSString stringWithUTF8String:machine];
    }
    free(machine);
    return result ?: [[UIDevice currentDevice] model];
}

@implementation KXHomeController {
    NSArray *_deviceRows; // of @[title, value]
}

- (instancetype)initWithStyle:(UITableViewStyle)style {
    self = [super initWithStyle:style];
    if (self != nil) {
        self.title = @"kx7";
        NSString *version = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"";
        UIDevice *device = [UIDevice currentDevice];
        _deviceRows = @[
            @[@"Версия", [@"kx7 " stringByAppendingString:version]],
            @[@"Система", [NSString stringWithFormat:@"%@ %@", device.systemName, device.systemVersion]],
            @[@"Устройство", KXHardwareModel()],
        ];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    // iOS 6: tintColor of a UINavigationBar is the colour of the bar itself
    self.navigationController.navigationBar.tintColor = [UIColor colorWithRed:0.25f green:0.53f blue:0.80f alpha:1.0f];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return KXHomeSectionCount;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == KXHomeSectionDevice ? (NSInteger)_deviceRows.count : 2;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == KXHomeSectionDevice ? @"kx7 для iOS 6" : nil;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == KXHomeSectionDevice) {
        return @"Первая сборка: приложение запускается на iOS 6. Вход в Telegram и чаты появятся в следующих версиях.";
    }
    return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *const identifier = @"KXValueCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:identifier];
    if (cell == nil) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:identifier];
    }
    if (indexPath.section == KXHomeSectionDevice) {
        NSArray *row = _deviceRows[(NSUInteger)indexPath.row];
        cell.textLabel.text = row[0];
        cell.detailTextLabel.text = row[1];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.accessoryType = UITableViewCellAccessoryNone;
    } else {
        BOOL creator = indexPath.row == 0;
        cell.textLabel.text = creator ? @"Создатель" : @"Создатель идеи";
        cell.detailTextLabel.text = [@"@" stringByAppendingString:creator ? KX_CREATOR : KX_IDEA_AUTHOR];
        cell.selectionStyle = UITableViewCellSelectionStyleBlue;
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == KXHomeSectionCredits) {
        KXOpenTelegramUsername(indexPath.row == 0 ? KX_CREATOR : KX_IDEA_AUTHOR);
    }
}

@end
