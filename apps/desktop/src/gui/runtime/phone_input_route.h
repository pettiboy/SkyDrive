#pragma once

namespace crossdesk {
// Own the default only for the lifetime of one approved phone session.
// Muting keeps the silent virtual input selected so a call cannot fall back
// to the Mac's room microphone. A manual change wins for the whole session.
class PhoneInputRoute {
 public:
  void BeginSession() { attempted_ = false; }
  bool ShouldSelect(bool active, bool fresh, bool already_selected) {
    if (!active || !fresh || attempted_) return false;
    attempted_ = true;
    return !already_selected;
  }
  void ManualChoice() { attempted_ = true; }
  bool Automatic() const { return !attempted_; }
 private:
  bool attempted_ = false;
};
}  // namespace crossdesk
