#import <AppKit/AppKit.h>
#import <CoreLocation/CoreLocation.h>
#import <CoreWLAN/CoreWLAN.h>
#import <SystemConfiguration/SystemConfiguration.h>

// The opaque OS profile is a second, device-local check; absent metadata never grants trust.
static NSString *profileID(NSString *interfaceName) {
    NSString *key = [NSString stringWithFormat:@"State:/Network/Interface/%@/AirPort", interfaceName];
    NSDictionary *airport = CFBridgingRelease(SCDynamicStoreCopyValue(NULL, (__bridge CFStringRef)key));
    key = [NSString stringWithFormat:@"State:/Network/Interface/%@/Link", interfaceName];
    NSDictionary *link = CFBridgingRelease(SCDynamicStoreCopyValue(NULL, (__bridge CFStringRef)key));
    if (![link[@"Active"] boolValue] || ![airport[@"Power Status"] boolValue] ||
        [airport[@"Busy"] boolValue]) {
        return nil;
    }
    id profile = airport[@"ProfileID"];
    return [profile isKindOfClass:[NSString class]] ? profile : nil;
}

@interface Detector : NSObject <NSApplicationDelegate, CLLocationManagerDelegate, CWEventDelegate>
@property (strong) NSString *ssid;
@property (strong) NSString *profile;
@property (strong) NSString *statusPath;
@property (strong) CLLocationManager *location;
@property (strong) CWWiFiClient *wifi;
@end

@implementation Detector
- (void) invalidate {
    [[NSFileManager defaultManager] removeItemAtPath:self.statusPath error:nil];
}

- (void) refresh {
    @autoreleasepool {
        CWInterface *wifi = [self.wifi interface];
        NSString *interfaceName = wifi.interfaceName;
        NSString *before = profileID(interfaceName);
        CWSecurity security = wifi.security;
        BOOL secure = security == kCWSecurityWPA2Personal ||
            security == kCWSecurityWPA3Personal || security == kCWSecurityWPA3Transition;
        BOOL authorized = self.location.authorizationStatus == kCLAuthorizationStatusAuthorizedAlways;
        if (!authorized || !secure || ![wifi.ssid isEqualToString:self.ssid] ||
            before.length != 64 || (self.profile.length && ![before isEqualToString:self.profile]) ||
            ![before isEqualToString:profileID(interfaceName)]) {
            [self invalidate];
            return;
        }
        NSString *status = [NSString stringWithFormat:@"%@ %@\n", interfaceName, before];
        NSString *directory = [self.statusPath stringByDeletingLastPathComponent];
        if (![[NSFileManager defaultManager] fileExistsAtPath:directory]) {
            [[NSFileManager defaultManager] createDirectoryAtPath:directory
                        withIntermediateDirectories:YES attributes:nil error:nil];
        }
        if (![status writeToFile:self.statusPath atomically:YES encoding:NSUTF8StringEncoding error:nil]) {
            [self invalidate];
        }
    }
}

- (void) changed {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self invalidate];
        [self refresh];
    });
}

- (void)ssidDidChangeForWiFiInterfaceWithName:(NSString *)interfaceName { (void)interfaceName; [self changed]; }
- (void)bssidDidChangeForWiFiInterfaceWithName:(NSString *)interfaceName { (void)interfaceName; [self changed]; }
- (void)linkDidChangeForWiFiInterfaceWithName:(NSString *)interfaceName { (void)interfaceName; [self changed]; }
- (void)powerStateDidChangeForWiFiInterfaceWithName:(NSString *)interfaceName { (void)interfaceName; [self changed]; }
- (void)locationManagerDidChangeAuthorization:(CLLocationManager *)manager { (void)manager; [self changed]; }
- (void)clientConnectionInvalidated {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self invalidate];
        [NSApp terminate:nil];
    });
}

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    (void)notification;
    [[NSFileManager defaultManager] createDirectoryAtPath:[self.statusPath stringByDeletingLastPathComponent]
                             withIntermediateDirectories:YES attributes:nil error:nil];
    [self invalidate];
    self.wifi = [CWWiFiClient sharedWiFiClient];
    self.wifi.delegate = self;
    for (NSNumber *event in @[@(CWEventTypeSSIDDidChange), @(CWEventTypeBSSIDDidChange),
                               @(CWEventTypeLinkDidChange), @(CWEventTypePowerDidChange)]) {
        [self.wifi startMonitoringEventWithType:event.integerValue error:nil];
    }
    self.location = [CLLocationManager new];
    self.location.delegate = self;
    if (self.location.authorizationStatus == kCLAuthorizationStatusNotDetermined) {
        [NSApp activateIgnoringOtherApps:YES];
        [self.location requestWhenInUseAuthorization];
    }
    [self refresh];
    [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *timer) {
        (void)timer;
        [self refresh];
    }];
    [[[NSWorkspace sharedWorkspace] notificationCenter] addObserverForName:NSWorkspaceWillSleepNotification
        object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *note) {
            (void)note;
            [self invalidate];
        }];
}

- (void)applicationWillTerminate:(NSNotification *)notification {
    (void)notification;
    [self invalidate];
}
@end

int main(int argc, const char **argv) {
    @autoreleasepool {
        if (argc != 4) return 1;
        Detector *detector = [Detector new];
        detector.ssid = @(argv[1]);
        detector.profile = @(argv[2]);
        detector.statusPath = @(argv[3]);
        NSApplication *app = [NSApplication sharedApplication];
        app.delegate = detector;
        [app setActivationPolicy:NSApplicationActivationPolicyAccessory];
        [app run];
    }
}
