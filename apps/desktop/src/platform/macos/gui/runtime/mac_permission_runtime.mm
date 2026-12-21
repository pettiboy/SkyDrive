#include "runtime/gui_runtime.h"
#include "mac_permission_guide.h"

#include <SDL3/SDL_timer.h>

#include "rd_log.h"

#include <ApplicationServices/ApplicationServices.h>
#include <CoreGraphics/CoreGraphics.h>
#include <CoreAudio/CoreAudio.h>
#include <IOKit/pwr_mgt/IOPMLib.h>
#import <AppKit/AppKit.h>
#import <AVFoundation/AVFoundation.h>
#include <ifaddrs.h>
#include <net/if.h>
#include <netinet/in.h>
#import <Network/Network.h>
#include <sys/socket.h>
#include <unistd.h>
#import <Foundation/Foundation.h>
#include <cstdlib>
#include <string>

namespace crossdesk {

namespace {
constexpr uint32_t kPermissionRefreshIntervalVisibleMs = 500;

NSURL* BundledMicrophoneInstaller() {
  NSBundle* bundle = NSBundle.mainBundle;
  if ([bundle.bundleURL.pathExtension isEqualToString:@"app"]) {
    return [bundle URLForResource:@"CrossDeskMicrophone" withExtension:@"pkg"];
  }
  // xmake run launches the executable with the component package beside it.
  NSURL* directory = [bundle.executableURL URLByDeletingLastPathComponent];
  NSURL* installer = [directory URLByAppendingPathComponent:@"CrossDeskMicrophone.pkg"];
  return [installer checkResourceIsReachableAndReturnError:nil] ? installer : nil;
}

AudioDeviceID PhoneMicrophone() {
  AudioObjectPropertyAddress address{kAudioHardwarePropertyTranslateUIDToDevice,
                                     kAudioObjectPropertyScopeGlobal,
                                     kAudioObjectPropertyElementMain};
  CFStringRef uid = CFSTR("cn.crossdesk.microphone.device");
  AudioDeviceID device = kAudioObjectUnknown;
  UInt32 size = sizeof(device);
  return AudioObjectGetPropertyData(kAudioObjectSystemObject, &address, sizeof(uid),
                                    &uid, &size, &device) == noErr ? device : kAudioObjectUnknown;
}

bool IsDefaultInput(AudioDeviceID phone) {
  if (phone == kAudioObjectUnknown) return false;
  AudioObjectPropertyAddress address{kAudioHardwarePropertyDefaultInputDevice,
                                     kAudioObjectPropertyScopeGlobal,
                                     kAudioObjectPropertyElementMain};
  AudioDeviceID current = kAudioObjectUnknown;
  UInt32 size = sizeof(current);
  return AudioObjectGetPropertyData(kAudioObjectSystemObject, &address, 0, nullptr,
                                    &size, &current) == noErr && current == phone;
}

void OpenPrivacyPreferences(const char *pane) {
  if (pane == nullptr || pane[0] == '\0') {
    return;
  }

  NSString* url = [@"x-apple.systempreferences:com.apple.preference.security?"
      stringByAppendingString:[NSString stringWithUTF8String:pane]];
  [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:url]];
}
} // namespace

void GuiRuntime::StartMacPermissionMigration(bool retry) {
  if (mac_permission_migration_task_.valid()) return;
  mac_permission_migration_failed_ = false;
  try {
    mac_permission_migration_task_ = std::async(
        std::launch::async, [retry] { return MigrateMacPermissions(retry); });
  } catch (const std::exception& error) {
    mac_permission_migration_failed_ = true;
    LOG_ERROR("Could not start macOS permission migration: {}", error.what());
  }
}

bool GuiRuntime::CheckScreenRecordingPermission() {
  // CGPreflightScreenCaptureAccess is available on macOS 10.15+
  if (@available(macOS 10.15, *)) {
    bool granted = CGPreflightScreenCaptureAccess();
    return granted;
  }
  // for older macOS versions, assume permission is granted
  return true;
}

bool GuiRuntime::CheckAccessibilityPermission() {
  NSDictionary *options = @{(__bridge id)kAXTrustedCheckOptionPrompt : @NO};
  bool trusted =
      AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)options);
  return trusted;
}

void GuiRuntime::RequestMacMicrophoneAccess() {
  DismissMacPermissionGuide();
  const auto status = [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio];
  if (status == AVAuthorizationStatusNotDetermined) {
    // Poll the result with the other permissions. No capture session is started.
    [AVCaptureDevice requestAccessForMediaType:AVMediaTypeAudio completionHandler:^(BOOL) {}];
  } else if (status != AVAuthorizationStatusAuthorized) {
    OpenPrivacyPreferences("Privacy_Microphone");
  }
}

namespace {
// Prefer a scoped link-local address as in Apple TN3179. On IPv4-only
// networks select a different on-link host, excluding broadcast and network
// addresses. The probe never sends a datagram or waits for a peer to reply.
nw_endpoint_t LocalEndpoint() {
  ifaddrs* addresses = nullptr;
  if (getifaddrs(&addresses) != 0) return nil;
  nw_endpoint_t endpoint = nil;
  for (auto* it = addresses; it; it = it->ifa_next) {
    if (!it->ifa_addr || !(it->ifa_flags & IFF_UP) ||
        !(it->ifa_flags & IFF_BROADCAST) || (it->ifa_flags & IFF_LOOPBACK)) continue;
    if (it->ifa_addr->sa_family == AF_INET6) {
      auto peer = *reinterpret_cast<const sockaddr_in6*>(it->ifa_addr);
      if (!IN6_IS_ADDR_LINKLOCAL(&peer.sin6_addr)) continue;
      peer.sin6_scope_id = if_nametoindex(it->ifa_name);
      if (!peer.sin6_scope_id) continue;
      peer.sin6_port = htons(9);
      arc4random_buf(&peer.sin6_addr.s6_addr[8], 8);
      endpoint = nw_endpoint_create_address(reinterpret_cast<const sockaddr*>(&peer));
      break;
    }
    if (!endpoint && it->ifa_addr->sa_family == AF_INET && it->ifa_netmask) {
      auto peer = *reinterpret_cast<const sockaddr_in*>(it->ifa_addr);
      const auto mask = reinterpret_cast<const sockaddr_in*>(it->ifa_netmask)->sin_addr.s_addr;
      if (ntohl(~mask) < 3 || !mask) continue;
      const auto network = peer.sin_addr.s_addr & mask;
      peer.sin_addr.s_addr = network | htonl(peer.sin_addr.s_addr == (network | htonl(1)) ? 2 : 1);
      peer.sin_port = htons(9);
      endpoint = nw_endpoint_create_address(reinterpret_cast<const sockaddr*>(&peer));
    }
  }
  freeifaddrs(addresses);
  return endpoint;
}
}  // namespace

void GuiRuntime::RequestLocalNetworkAccess() {
  if (!mac_network_privacy_available_ || mac_local_path_->load() == LocalPath::checking) return;
  mac_network_review_ = false;
  // A separate result per attempt keeps late callbacks from updating a newer
  // check or referencing a destroyed GUI. All callbacks use the main queue.
  auto result = std::make_shared<LocalPathResult>(LocalPath::checking);
  mac_local_path_ = result;
  auto endpoint = LocalEndpoint();
  if (!endpoint) {
    result->store(LocalPath::retry);
    return;
  }
  auto parameters = nw_parameters_create_secure_udp(
      NW_PARAMETERS_DISABLE_PROTOCOL, NW_PARAMETERS_DEFAULT_CONFIGURATION);
  auto connection = nw_connection_create(endpoint, parameters);
  if (!connection) {
    result->store(LocalPath::retry);
    return;
  }
  nw_connection_set_queue(connection, dispatch_get_main_queue());
  __weak nw_connection_t weakConnection = connection;
  nw_connection_set_state_changed_handler(connection, ^(nw_connection_state_t state, nw_error_t) {
    auto current = weakConnection;
    if (!current || result->load() != LocalPath::checking) return;
    if (state == nw_connection_state_ready) {
      result->store(LocalPath::available);
    } else if (state == nw_connection_state_failed) {
      auto path = nw_connection_copy_current_path(current);
      result->store(path && nw_path_get_unsatisfied_reason(path) == nw_path_unsatisfied_reason_local_network_denied
                        ? LocalPath::blocked : LocalPath::retry);
    } else {
      return;  // Waiting can also mean the system alert is still open.
    }
    nw_connection_cancel(current);
  });
  nw_connection_start(connection);
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 8 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
    if (result->load() != LocalPath::checking) return;
    auto path = nw_connection_copy_current_path(connection);
    result->store(path && nw_path_get_unsatisfied_reason(path) == nw_path_unsatisfied_reason_local_network_denied
                      ? LocalPath::blocked : LocalPath::retry);
    nw_connection_cancel(connection);
  });
}

void GuiRuntime::ReviewLocalNetworkAccess() {
  DismissMacPermissionGuide();
  if (mac_local_path_->load() != LocalPath::blocked) return;
  mac_network_review_ = true;
  mac_network_left_app_ = false;
  OpenPrivacyPreferences("Privacy_LocalNetwork");
  phone_notice_ = "Privacy & Security → Local Network → SkyDrive. Pairing is still available.";
}

void GuiRuntime::OpenMacMicrophoneInstaller() {
  NSURL* installer = BundledMicrophoneInstaller();
  if (!installer || ![NSWorkspace.sharedWorkspace openURL:installer])
    phone_notice_ = "Couldn’t open the bundled microphone installer.";
  else phone_notice_ = "Approve the installer on this Mac. You can skip audio while it finishes.";
}

// Explicit recovery only. This is never invoked by detection or installation.
void GuiRuntime::ConfirmAudioRestart() {
  NSAlert* alert = [[NSAlert alloc] init];
  alert.messageText = @"Restart all Mac audio?";
  alert.informativeText = @"Calls and active voice sessions may disconnect. Finish your call first. macOS will ask for administrator approval.";
  [alert addButtonWithTitle:@"Later"];
  [alert addButtonWithTitle:@"Restart audio"];
  if ([alert runModal] != NSAlertSecondButtonReturn) return;
  NSString* source = @"do shell script \"/usr/bin/killall -TERM coreaudiod\" with administrator privileges";
  // No interpolation of peer data, file names or user-supplied shell input.
  NSDictionary* error = nil;
  NSAppleScript* script = [[NSAppleScript alloc] initWithSource:source];
  [script executeAndReturnError:&error];
  phone_notice_ = error ? "Audio restart cancelled or unavailable." : "Waiting for the driver. Check again shortly.";
  RefreshMacPermissionStatus(true);
}

// Local opt-in for this run only. The display can sleep and the screen can lock.
// macOS drops a process's assertions on exit, including abnormal termination.
bool GuiRuntime::ToggleSkyDriveAwake() {
  static IOPMAssertionID assertion = kIOPMNullAssertionID;
  if (assertion != kIOPMNullAssertionID) {
    if (IOPMAssertionRelease(assertion) == kIOReturnSuccess) assertion = kIOPMNullAssertionID;
  } else {
    IOPMAssertionID created = kIOPMNullAssertionID;
    if (IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleSystemSleep,
                                    kIOPMAssertionLevelOn, CFSTR("SkyDrive phone access"),
                                    &created) == kIOReturnSuccess) assertion = created;
  }
  return assertion != kIOPMNullAssertionID;
}

void GuiRuntime::OpenAccessibilityPreferences() {
  if (mac_permission_migration_task_.valid()) return;
  ArmMacPermissionGuide(MacPermissionPane::Accessibility);
  if (!mac_accessibility_permission_requested_) {
    NSDictionary *options = @{(__bridge id)kAXTrustedCheckOptionPrompt : @YES};
    AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)options);
    phone_notice_ = "No prompt? Choose Settings beside Accessibility and enable SkyDrive.";
  } else {
    OpenPrivacyPreferences("Privacy_Accessibility");
  }
}

void GuiRuntime::OpenScreenRecordingPreferences() {
  if (mac_permission_migration_task_.valid()) return;
  ArmMacPermissionGuide(MacPermissionPane::ScreenRecording);
  if (@available(macOS 10.15, *)) {
    if (!mac_screen_recording_permission_requested_) {
      CGRequestScreenCaptureAccess();
      phone_notice_ = "If macOS asks, quit and reopen SkyDrive to finish setup.";
    } else {
      OpenPrivacyPreferences("Privacy_ScreenCapture");
    }
  } else {
    OpenPrivacyPreferences("Privacy_ScreenCapture");
  }
}

void GuiRuntime::RefreshMacPermissionStatus(bool force) {
  if (mac_permission_migration_task_.valid() &&
      mac_permission_migration_task_.wait_for(std::chrono::seconds(0)) ==
          std::future_status::ready) {
    try {
      const auto result = mac_permission_migration_task_.get();
      mac_permission_migration_failed_ = result.needs_repair;
      if (result.needs_repair) LOG_WARN("macOS permission migration: {}", result.detail);
    } catch (const std::exception& error) {
      mac_permission_migration_failed_ = true;
      LOG_ERROR("macOS permission migration failed: {}", error.what());
    }
    force = true;
  }
  const uint32_t now = static_cast<uint32_t>(SDL_GetTicks());
  if (!force && mac_permission_status_initialized_ &&
      now - mac_permission_last_check_tick_ <
          kPermissionRefreshIntervalVisibleMs) {
    return;
  }

  const auto mic = [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio];
  mac_microphone_granted_ = mic == AVAuthorizationStatusAuthorized;
  mac_microphone_decided_ = mic != AVAuthorizationStatusNotDetermined;
  if (@available(macOS 15.0, *)) mac_network_privacy_available_ = true;
  if (mac_network_review_) {
    if (!NSApp.isActive) mac_network_left_app_ = true;
    else if (mac_network_left_app_) {
      phone_notice_.clear();
      RequestLocalNetworkAccess();
    }
  }
  const AudioDeviceID phone = PhoneMicrophone();
  mac_phone_input_selected_ = IsDefaultInput(phone);
  // Installation can finish while Core Audio still has no device. Refresh
  // the driver state on the same throttled schedule as the other checks.
  mac_microphone_installer_available_ = BundledMicrophoneInstaller() != nil;
  if (phone != kAudioObjectUnknown) {
    mac_microphone_state_ = MacMicrophoneState::ready;
  } else {
    NSString* binary = @"/Library/Audio/Plug-Ins/HAL/CrossDeskMicrophone.driver/Contents/MacOS/CrossDeskMicrophone";
    mac_microphone_state_ = [NSFileManager.defaultManager isExecutableFileAtPath:binary]
                                ? MacMicrophoneState::restart_required
                                : MacMicrophoneState::missing;
  }
  const bool old_screen_recording_granted =
      mac_screen_recording_permission_granted_;
  const bool old_accessibility_granted = mac_accessibility_permission_granted_;

  mac_screen_recording_permission_granted_ = CheckScreenRecordingPermission();
  mac_accessibility_permission_granted_ = CheckAccessibilityPermission();
  UpdateMacPermissionGuide(mac_screen_recording_permission_granted_,
                           mac_accessibility_permission_granted_);
  mac_permission_last_check_tick_ = now;
  mac_permission_status_initialized_ = true;

  if (old_screen_recording_granted !=
          mac_screen_recording_permission_granted_ ||
      old_accessibility_granted != mac_accessibility_permission_granted_) {
    LOG_INFO("macOS permission status: screen_recording={}, accessibility={}",
             mac_screen_recording_permission_granted_,
             mac_accessibility_permission_granted_);
  }
}

bool GuiRuntime::EnsureMacScreenRecordingPermission() {
  RefreshMacPermissionStatus(false);
  if (mac_screen_recording_permission_granted_) {
    return true;
  }

  show_request_permission_window_ = !mac_permission_dialog_dismissed_;
  return false;
}

bool GuiRuntime::EnsureMacAccessibilityPermission() {
  RefreshMacPermissionStatus(false);
  if (mac_accessibility_permission_granted_) {
    return true;
  }

  show_request_permission_window_ = !mac_permission_dialog_dismissed_;
  return false;
}

} // namespace crossdesk

#include "skydrive_qr.h"

namespace crossdesk {
namespace {
NSURL* ChatGPTURL() {
  for (NSString* identifier in @[@"com.openai.codex", @"com.openai.chat"]) {
    NSURL* app = [NSWorkspace.sharedWorkspace URLForApplicationWithBundleIdentifier:identifier];
    if ([app.lastPathComponent isEqualToString:@"ChatGPT.app"]) return app;
  }
  return nil;
}
NSRunningApplication* RunningSkydive() {
  for (NSRunningApplication* app in NSWorkspace.sharedWorkspace.runningApplications)
    if ([app.localizedName isEqualToString:@"Skydive"]) return app;
  return nil;
}
}

bool GuiRuntime::ChatGPTInstalled() {
  if (@available(macOS 26.0, *)) return ChatGPTURL() != nil;
  return false;
}
bool GuiRuntime::SkydiveRunning() { return RunningSkydive() != nil; }
bool GuiRuntime::AutoSkydive(bool toggle) {
  NSUserDefaults* prefs = NSUserDefaults.standardUserDefaults;
  NSString* key = @"SkyRelaySkipSkydive";
  if (toggle) [prefs setBool:![prefs boolForKey:key] forKey:key];
  return ![prefs boolForKey:key];
}
void GuiRuntime::RequestSkydive() {
  if (NSRunningApplication* running = RunningSkydive()) {
    [running activateWithOptions:0];
    skydive_status_ = "Already running";
    return;
  }
  if (!ChatGPTInstalled()) {
    skydive_status_ = "Requires ChatGPT on macOS 26 or later";
    return;
  }
  NSURL* url = ChatGPTURL();
  NSString* identifier = [NSBundle bundleWithURL:url].bundleIdentifier;
  if (!identifier) { skydive_status_ = "Open ChatGPT manually"; return; }
  if (![NSRunningApplication runningApplicationsWithBundleIdentifier:identifier].count) {
    NSWorkspaceOpenConfiguration* options = [NSWorkspaceOpenConfiguration configuration];
    options.activates = YES;
    [NSWorkspace.sharedWorkspace openApplicationAtURL:url configuration:options
        completionHandler:nil];
    skydive_status_ = "Starting ChatGPT…";
    return;
  }
  if (!CheckAccessibilityPermission()) {
    skydive_status_ = "Choose Skydive in ChatGPT";
    return;
  }
  // Documented global shortcut. Never toggle listening, request access,
  // or send a second shortcut when an existing session is detected.
  CGEventRef down = CGEventCreateKeyboardEvent(nullptr, 49, true);
  CGEventRef up = CGEventCreateKeyboardEvent(nullptr, 49, false);
  if (down && up) {
    CGEventSetFlags(down,kCGEventFlagMaskControl);
    CGEventSetFlags(up,kCGEventFlagMaskControl);
    CGEventPost(kCGHIDEventTap,down);
    CGEventPost(kCGHIDEventTap,up);
  }
  if (down) CFRelease(down);
  if (up) CFRelease(up);
  skydive_status_ = "If hidden, choose Skydive in ChatGPT";
}

bool GuiRuntime::SwitchPhoneInput(bool restore) {
  if (restore && !input_switched_) return true;
  AudioDeviceID phone = PhoneMicrophone(), current = kAudioObjectUnknown;
  AudioObjectPropertyAddress addr{kAudioHardwarePropertyDefaultInputDevice,
      kAudioObjectPropertyScopeGlobal,kAudioObjectPropertyElementMain};
  UInt32 size = sizeof(current);
  if (AudioObjectGetPropertyData(kAudioObjectSystemObject,&addr,0,nullptr,&size,&current) != noErr)
    return false;
  if (restore && current != phone) {
    // Another app or the user changed it. Do not override that choice.
    input_switched_ = false;
    return true;
  }
  if (!restore) {
    if (current == kAudioObjectUnknown || phone == kAudioObjectUnknown ||
        !virtual_microphone_.HasRecentAudio()) return false;
    if (current == phone) return true;
    previous_input_ = current;
  }
  AudioDeviceID target = restore ? previous_input_ : phone;
  if (AudioObjectSetPropertyData(kAudioObjectSystemObject,&addr,0,nullptr,sizeof(target),&target) != noErr)
    return false;
  input_switched_ = !restore;
  mac_phone_input_selected_ = !restore;
  return true;
}

std::vector<uint8_t> GuiRuntime::MakePairingQR(const std::string& payload, unsigned& side) {
  return skydrive::MakePairingQR(payload,side);
}
} // namespace crossdesk
