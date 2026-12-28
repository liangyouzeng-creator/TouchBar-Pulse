#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

BOOL PulseHapticIsTrusted(BOOL prompt);
BOOL PulseHapticSetEnabled(BOOL enabled, NSInteger strength, BOOL tapSound);
void PulseHapticPulseTest(NSInteger strength);
BOOL PulsePresentSystemModalTouchBar(NSTouchBar *touchBar);
void PulseDismissSystemModalTouchBar(NSTouchBar *touchBar);

NS_ASSUME_NONNULL_END
