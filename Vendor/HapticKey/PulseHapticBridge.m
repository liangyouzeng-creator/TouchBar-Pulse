#import "PulseHapticBridge.h"
#import "HTKEventListener.h"
#import "HTKHapticFeedback.h"
#import "HTKMultitouchActuator.h"
#import "HTKTapGestureEventListener.h"

@import AppKit;
@import ApplicationServices;

extern void DFRElementSetControlStripPresenceForIdentifier(NSTouchBarItemIdentifier identifier, BOOL present);
extern void DFRSystemModalShowsCloseBoxWhenFrontMost(BOOL show);

@interface NSTouchBarItem (PulsePrivateTray)
+ (void)addSystemTrayItem:(NSTouchBarItem *)item;
@end

@interface NSTouchBar (PulsePrivateModal)
+ (void)presentSystemModalTouchBar:(NSTouchBar *)touchBar placement:(long long)placement systemTrayItemIdentifier:(nullable NSTouchBarItemIdentifier)identifier;
+ (void)presentSystemModalTouchBar:(NSTouchBar *)touchBar systemTrayItemIdentifier:(nullable NSTouchBarItemIdentifier)identifier;
+ (void)dismissSystemModalTouchBar:(NSTouchBar *)touchBar;
@end

static HTKHapticFeedback *gPulseHaptic = nil;
static NSTouchBarItemIdentifier const kPulseArcadeTrayId = @"local.touchbar.pulse.arcade.tray";
static NSCustomTouchBarItem *gPulseTrayItem = nil;

static HTKHapticFeedbackType PulseMapStrength(NSInteger strength) {
    switch (strength) {
        case 0: return HTKHapticFeedbackTypeWeak;
        case 2: return HTKHapticFeedbackTypeStrong;
        default: return HTKHapticFeedbackTypeMedium;
    }
}

BOOL PulseHapticIsTrusted(BOOL prompt) {
    if (prompt) {
        NSDictionary *opts = @{(__bridge NSString *)kAXTrustedCheckOptionPrompt: @YES};
        return AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)opts);
    }
    return AXIsProcessTrusted();
}

BOOL PulseHapticSetEnabled(BOOL enabled, NSInteger strength, BOOL tapSound) {
    if (!gPulseHaptic) {
        HTKTapGestureEventListener *listener = [[HTKTapGestureEventListener alloc] init];
        gPulseHaptic = [[HTKHapticFeedback alloc] initWithEventListener:listener];
    }
    gPulseHaptic.type = PulseMapStrength(strength);
    gPulseHaptic.soundType = tapSound ? HTKSoundFeedbackTypeDefault : HTKSoundFeedbackTypeNone;
    gPulseHaptic.soundVolume = 0.5f;
    if (!enabled) {
        gPulseHaptic.enabled = NO;
        return NO;
    }
    if (!PulseHapticIsTrusted(NO)) {
        gPulseHaptic.enabled = NO;
        return NO;
    }
    gPulseHaptic.enabled = YES;
    return gPulseHaptic.isEnabled;
}

void PulseHapticPulseTest(NSInteger strength) {
    SInt32 aid = (strength == 0) ? 3 : ((strength == 2) ? 6 : 4);
    [[HTKMultitouchActuator sharedActuator] actuateActuationID:aid unknown1:0 unknown2:0.0f unknown3:2.0f];
}

BOOL PulsePresentSystemModalTouchBar(NSTouchBar *touchBar) {
    if (!gPulseTrayItem) {
        gPulseTrayItem = [[NSCustomTouchBarItem alloc] initWithIdentifier:kPulseArcadeTrayId];
        gPulseTrayItem.view = [NSButton buttonWithTitle:@"🎮" target:nil action:nil];
        [NSTouchBarItem addSystemTrayItem:gPulseTrayItem];
    }
    DFRSystemModalShowsCloseBoxWhenFrontMost(YES);
    DFRElementSetControlStripPresenceForIdentifier(kPulseArcadeTrayId, YES);
    SEL selPlacement = @selector(presentSystemModalTouchBar:placement:systemTrayItemIdentifier:);
    if ([NSTouchBar respondsToSelector:selPlacement]) {
        [NSTouchBar presentSystemModalTouchBar:touchBar placement:1 systemTrayItemIdentifier:kPulseArcadeTrayId];
        return YES;
    }
    SEL selBasic = @selector(presentSystemModalTouchBar:systemTrayItemIdentifier:);
    if ([NSTouchBar respondsToSelector:selBasic]) {
        [NSTouchBar presentSystemModalTouchBar:touchBar systemTrayItemIdentifier:kPulseArcadeTrayId];
        return YES;
    }
    return NO;
}

void PulseDismissSystemModalTouchBar(NSTouchBar *touchBar) {
    SEL selDismiss = @selector(dismissSystemModalTouchBar:);
    if ([NSTouchBar respondsToSelector:selDismiss]) {
        [NSTouchBar dismissSystemModalTouchBar:touchBar];
    }
    DFRElementSetControlStripPresenceForIdentifier(kPulseArcadeTrayId, NO);
}
