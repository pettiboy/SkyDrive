#include "runtime/gui_runtime.h"

#include <SDL3/SDL_timer.h>

#include "rd_log.h"

#include <ApplicationServices/ApplicationServices.h>
#include <CoreGraphics/CoreGraphics.h>
#include <CoreAudio/CoreAudio.h>
#include <IOKit/pwr_mgt/IOPMLib.h>
#import <AppKit/AppKit.h>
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

  std::string command =
      "open \"x-apple.systempreferences:com.apple.preference.security?";
  command += pane;
  command += "\"";
  system(command.c_str());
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

void GuiRuntime::OpenMacMicrophoneInstaller() {
  NSURL* installer = BundledMicrophoneInstaller();
  if (installer && ![NSWorkspace.sharedWorkspace openURL:installer])
    LOG_WARN("Cannot open the bundled CrossDesk Microphone installer");
}

// Local opt-in for this run only. The display can sleep and the screen can lock.
// macOS drops a process's assertions on exit, including abnormal termination.
bool GuiRuntime::ToggleSkyRelayAwake() {
  static IOPMAssertionID assertion = kIOPMNullAssertionID;
  if (assertion != kIOPMNullAssertionID) {
    if (IOPMAssertionRelease(assertion) == kIOReturnSuccess) assertion = kIOPMNullAssertionID;
  } else {
    IOPMAssertionID created = kIOPMNullAssertionID;
    if (IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleSystemSleep,
                                    kIOPMAssertionLevelOn, CFSTR("SkyRelay phone access"),
                                    &created) == kIOReturnSuccess) assertion = created;
  }
  return assertion != kIOPMNullAssertionID;
}

void GuiRuntime::OpenAccessibilityPreferences() {
  if (mac_permission_migration_task_.valid()) return;
  if (!mac_accessibility_permission_requested_) {
    NSDictionary *options = @{(__bridge id)kAXTrustedCheckOptionPrompt : @YES};
    AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)options);
  } else {
    OpenPrivacyPreferences("Privacy_Accessibility");
  }
}

void GuiRuntime::OpenScreenRecordingPreferences() {
  if (mac_permission_migration_task_.valid()) return;
  if (@available(macOS 10.15, *)) {
    if (!mac_screen_recording_permission_requested_) {
      CGRequestScreenCaptureAccess();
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

  const AudioDeviceID phone = PhoneMicrophone();
  mac_phone_input_selected_ = IsDefaultInput(phone);
  if (!mac_permission_status_initialized_ || show_request_permission_window_ ||
      mac_permission_dialog_requested_ ||
      (phone != kAudioObjectUnknown) != (mac_microphone_state_ == MacMicrophoneState::ready)) {
    mac_microphone_installer_available_ = BundledMicrophoneInstaller() != nil;
    if (phone != kAudioObjectUnknown) {
      mac_microphone_state_ = MacMicrophoneState::ready;
    } else {
      NSString* binary = @"/Library/Audio/Plug-Ins/HAL/CrossDeskMicrophone.driver/Contents/MacOS/CrossDeskMicrophone";
      mac_microphone_state_ = [NSFileManager.defaultManager isExecutableFileAtPath:binary]
                                  ? MacMicrophoneState::restart_required
                                  : MacMicrophoneState::missing;
    }
  }
  const bool old_screen_recording_granted =
      mac_screen_recording_permission_granted_;
  const bool old_accessibility_granted = mac_accessibility_permission_granted_;

  mac_screen_recording_permission_granted_ = CheckScreenRecordingPermission();
  mac_accessibility_permission_granted_ = CheckAccessibilityPermission();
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
