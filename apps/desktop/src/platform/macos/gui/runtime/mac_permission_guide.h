#pragma once

namespace crossdesk {
enum class MacPermissionPane { ScreenRecording, Accessibility };

// Main thread only. The guide follows an explicit setup action and never
// requests a permission or opens System Settings on its own.
void ArmMacPermissionGuide(MacPermissionPane pane);
void DismissMacPermissionGuide();
void UpdateMacPermissionGuide(bool screenGranted, bool accessibilityGranted);
}  // namespace crossdesk
