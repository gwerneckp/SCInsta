#import "../../Utils.h"
#import "../../InstagramHeaders.h"

// * Replace the Threads button at the top of your profile with a notifications (heart) button
//
// Without the feed tab, the only entry point to the activity feed (likes, comments,
// follow requests) is gone. This repurposes the Threads button on your own profile.

@interface IGProfileNavigationItemsController : NSObject
@end

@interface IGActivityFeedContainerViewController : UIViewController
- (id)initWithUserSession:(id)session accountSwitcherPresenter:(id)presenter presentationDelegate:(id)delegate;
@end

@interface IGTabBarController (SCIProfileActivity)
- (id)userSession;
- (id)activityFeedViewController;
- (void)_newsButtonPressed;
@end

static BOOL sciProfileActivityEnabled(void) {
    return [SCIUtils getBoolPref:@"profile_activity_button"];
}

static UIImage *sciHeartImage(void) {
    static UIImage *image;
    static dispatch_once_t onceToken;

    dispatch_once(&onceToken, ^{
        // Instagram's own heart icon (same family as the profile menu icon), from FBSharedFramework's asset catalog
        NSString *frameworkPath = [[[NSBundle mainBundle] privateFrameworksPath] stringByAppendingPathComponent:@"FBSharedFramework.framework"];
        NSBundle *framework = [NSBundle bundleWithPath:frameworkPath];

        for (NSString *name in @[@"ig_icon_heart_pano_outline_24", @"ig_icon_heart_outline_24"]) {
            image = [UIImage imageNamed:name inBundle:framework compatibleWithTraitCollection:nil]
                 ?: [UIImage imageNamed:name];
            if (image) break;
        }

        // Fallback: SF Symbol
        if (!image) {
            UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:20.0 weight:UIImageSymbolWeightMedium];
            image = [UIImage systemImageNamed:@"heart" withConfiguration:config];
        }

        image = [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    });

    return image;
}

static BOOL sciIsThreadsAction(SEL action) {
    return action == NSSelectorFromString(@"_onBarcelonaButtonTapped:");
}

static IGTabBarController *sciFindTabBarController(UIViewController *from) {
    UIViewController *vc = from;

    while (vc) {
        if ([vc isKindOfClass:%c(IGTabBarController)]) return (IGTabBarController *)vc;
        vc = vc.parentViewController ?: vc.presentingViewController;
    }

    // Fall back to searching from the window's root
    UIViewController *root = from.view.window.rootViewController;
    NSMutableArray<UIViewController *> *queue = root ? [NSMutableArray arrayWithObject:root] : [NSMutableArray array];

    while ([queue count] > 0) {
        UIViewController *current = queue[0];
        [queue removeObjectAtIndex:0];

        if ([current isKindOfClass:%c(IGTabBarController)]) return (IGTabBarController *)current;
        [queue addObjectsFromArray:current.childViewControllers];
    }

    return nil;
}

static void sciOpenActivityFeed(UIViewController *from) {
    UINavigationController *nav = from.navigationController;
    IGTabBarController *tabBar = sciFindTabBarController(from);

    NSLog(@"[SCInsta] Opening activity feed (nav: %@, tab bar: %@)", nav, tabBar);

    // 1. Instagram's own activity feed view controller, if it isn't already on screen
    if (nav && [tabBar respondsToSelector:@selector(activityFeedViewController)]) {
        UIViewController *feed = [tabBar activityFeedViewController];

        if ([feed isKindOfClass:[UIViewController class]] && !feed.parentViewController && !feed.presentingViewController) {
            [nav pushViewController:feed animated:YES];
            return;
        }
    }

    // 2. A fresh activity feed container
    id userSession = [tabBar respondsToSelector:@selector(userSession)] ? [tabBar userSession] : nil;

    if (nav && userSession && %c(IGActivityFeedContainerViewController)) {
        UIViewController *feed = [[%c(IGActivityFeedContainerViewController) alloc] initWithUserSession:userSession
                                                                               accountSwitcherPresenter:nil
                                                                                   presentationDelegate:nil];

        if (feed) {
            [nav pushViewController:feed animated:YES];
            return;
        }
    }

    // 3. Whatever the old news tab button did
    if ([tabBar respondsToSelector:@selector(_newsButtonPressed)]) {
        [tabBar _newsButtonPressed];
        return;
    }

    [SCIUtils showErrorHUDWithDescription:@"Couldn't open notifications"];
}

///////////////////////////////////////////////

%hook IGBadgedNavigationButton
- (id)initWithIcon:(id)icon target:(id)target action:(SEL)action buttonType:(unsigned long long)type launcherSet:(id)set {
    BOOL isThreads = sciProfileActivityEnabled() && sciIsThreadsAction(action);

    if (isThreads && [icon isKindOfClass:[UIImage class]]) {
        icon = sciHeartImage();
    }

    self = %orig(icon, target, action, type, set);

    if (self && isThreads) {
        UIButton *iconButton = [SCIUtils getIvarForObj:self name:"_iconButton"];

        if ([iconButton isKindOfClass:[UIButton class]]) {
            [iconButton setImage:sciHeartImage() forState:UIControlStateNormal];
        }

        self.accessibilityLabel = @"Notifications";
    }

    return self;
}
%end

%hook IGProfileNavigationItemsController
- (void)_onBarcelonaButtonTapped:(id)sender {
    if (!sciProfileActivityEnabled()) return %orig(sender);

    UIViewController *vc = [SCIUtils getIvarForObj:self name:"_viewController"];
    sciOpenActivityFeed(vc);
}

// Don't show the Threads reply/mention badge on the heart
- (void)_updateThreadsBadgeCount:(long long)count showDotBadge:(_Bool)badge replyCount:(long long)replyCount mentionCount:(long long)mentionCount quoteCount:(long long)quoteCount messageCount:(long long)messageCount {
    if (sciProfileActivityEnabled()) return;

    %orig(count, badge, replyCount, mentionCount, quoteCount, messageCount);
}
%end
