/*
 * Phoenix is released under the MIT License. Refer to https://github.com/kasper/phoenix/blob/master/LICENSE.md
 */

@import Cocoa;

#import "PHAccessibilityObserver.h"
#import "PHAXObserver.h"

@interface PHAccessibilityObserver ()

@property NSMutableDictionary<NSNumber *, PHAXObserver *> *observers;

@end

@implementation PHAccessibilityObserver

static NSString *const NSWorkspaceRunningApplicationsKeyPath = @"runningApplications";
static PHAccessibilityObserver *PHSharedAccessibilityObserver;

+ (NSArray<NSString *> *)observedNotifications {
    static NSArray<NSString *> *notifications;

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        notifications = @[
            NSAccessibilityWindowCreatedNotification,
            NSAccessibilityUIElementDestroyedNotification,
            NSAccessibilityFocusedWindowChangedNotification,
            NSAccessibilityWindowMovedNotification,
            NSAccessibilityWindowResizedNotification,
            NSAccessibilityWindowMiniaturizedNotification,
            NSAccessibilityWindowDeminiaturizedNotification
        ];
    });

    return notifications;
}

#pragma mark - Initialising

- (instancetype)init {
    if (self = [super init]) {
        self.observers = [NSMutableDictionary dictionary];

        // Initialise observers for currently running applications
        [self observeApps:[NSWorkspace sharedWorkspace].runningApplications];

        // Observe changes in running applications
        [[NSWorkspace sharedWorkspace] addObserver:self
                                        forKeyPath:NSWorkspaceRunningApplicationsKeyPath
                                           options:NSKeyValueObservingOptionNew | NSKeyValueObservingOptionOld
                                           context:NULL];
    }

    return self;
}

+ (instancetype)observer {
    return [[self alloc] init];
}

+ (void)enableIfNeededForNotification:(NSString *)notification {
    if (![[self observedNotifications] containsObject:notification]) {
        return;
    }

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        PHSharedAccessibilityObserver = [self observer];
    });
}

#pragma mark - Deallocing

- (void)dealloc {
    [[NSWorkspace sharedWorkspace] removeObserver:self forKeyPath:NSWorkspaceRunningApplicationsKeyPath];
}

#pragma mark - Observing

- (BOOL)shouldObserveApp:(NSRunningApplication *)app {
    return app.processIdentifier > 0 && !app.terminated &&
           app.activationPolicy == NSApplicationActivationPolicyRegular &&
           ![app.bundleIdentifier isEqualToString:[NSBundle mainBundle].bundleIdentifier];
}

- (void)observeApps:(NSArray<NSRunningApplication *> *)apps {
    for (NSRunningApplication *app in apps) {
        if (![self shouldObserveApp:app]) {
            continue;
        }

        self.observers[@(app.processIdentifier)] = [[PHAXObserver alloc] initWithApp:app];
    }
}

- (void)removeApps:(NSArray<NSRunningApplication *> *)apps {
    for (NSRunningApplication *app in apps) {
        [self.observers removeObjectForKey:@(app.processIdentifier)];
    }
}

#pragma mark - KVO

- (void)observeValueForKeyPath:(NSString *)keyPath
                      ofObject:(id)__unused object
                        change:(NSDictionary<NSString *, id> *)change
                       context:(void *)__unused context {
    if ([keyPath isEqualToString:NSWorkspaceRunningApplicationsKeyPath]) {
        NSUInteger kind = [change[NSKeyValueChangeKindKey] unsignedIntegerValue];

        // Observe new apps
        if (kind == NSKeyValueChangeInsertion) {
            [self observeApps:change[NSKeyValueChangeNewKey]];
            return;
        }

        // Remove old apps
        if (kind == NSKeyValueChangeRemoval) {
            [self removeApps:change[NSKeyValueChangeOldKey]];
        }
    }
}

@end
