// Kept with GuiApplication's SlintUi implementation. All changes to the
// pairing window and the user's audio selection run on the UI thread.
void GuiApplication::RelayAction(const std::string& action) {
  phone_notice_.clear();
  if (action == "mac-mic") {
    RequestMacMicrophoneAccess();
  } else if (action == "local-network") {
    RequestLocalNetworkAccess();
  } else if (action == "network-settings") {
    ReviewLocalNetworkAccess();
  } else if (action == "restart-audio") {
    if (mac_microphone_state_ == MacMicrophoneState::restart_required && !virtual_microphone_.IsReceiving())
      ConfirmAudioRestart();
  } else if (action == "check") {
    RefreshMacPermissionStatus(true);
    ui_->main->set_relay_installed(ChatGPTInstalled());
    if (!ChatGPTInstalled()) phone_notice_ = "Open ChatGPT on a supported Mac to finish setting up Skydive.";
  } else if (action == "auto") {
    auto_skydive_ = AutoSkydive(true);
  } else if (action == "open" && !active_nonce_.empty()) {
    RequestSkydive();
  } else if (action == "restore" || action == "switch") {
    phone_route_.ManualChoice();
    if (!SwitchPhoneInput(action == "restore"))
      phone_notice_ = "Input switch failed. Check Sound settings.";
    RefreshMacPermissionStatus(true);
  } else if (action == "pair" || action == "cancel") {
    if (!active_nonce_.empty() || !pending_nonce_.empty()) return;
    scan_window_ = {};
    ui_->main->set_relay_code({});
    pairing_ = false;
    if (action == "cancel") {
      if (!pairing_id_.empty()) ManageInvite(false,"revoke");
      return;
    }
    if (!CheckScreenRecordingPermission() || !trusted_devices_) {
      phone_notice_ = "Screen access and a local signing identity are required.";
      return;
    }
    if (!trusted_devices_->List().empty()) {
      phone_notice_ = "Unpair the current phone before pairing another.";
      return;
    }
    if (!HasRegistration() || !signal_connected_ || !IdConnectionsAllowed() ||
        ui_->main->get_lan_mode() || enable_self_hosted_) {
      phone_notice_ = "Connect to the default SkyDrive network and try again.";
      return;
    }
    {
      std::lock_guard lock(cloud_invite_.mutex);
      if (!cloud_invite_.request.empty() && cloud_invite_.action != "status") {
        phone_notice_ = "Finishing the previous request. Try again in a moment.";
        return;
      }
      pairing_id_ = cloud_invite_.active.id;
    }
    pairing_ = true;
    invite_deadline_ = std::chrono::steady_clock::now() + std::chrono::seconds(15);
    ManageInvite(false,"issue",10,1);
  } else if (action == "end") {
    // End local authorization immediately, even if signaling is offline.
    {
      std::lock_guard lock(controller_trust_mutex_);
      for (auto& [id,state] : controller_trust_) state.invalid = true;
    }
    TickControllerTrust();
    SwitchPhoneInput(true);
  } else if (action == "trust" || action == "once" || action == "decline") {
    std::lock_guard lock(controller_trust_mutex_);
    for (auto& [id,state] : controller_trust_) {
      if (!state.pending || !state.verified || state.invalid || state.closing ||
          state.nonce != pending_nonce_ || state.scan_key.empty() ||
          std::chrono::steady_clock::now() >= state.deadline) continue;
      if (action == "decline") state.invalid = true;
      else {
        if (!trusted_devices_ || !trusted_devices_->List().empty()) {
          state.invalid = true;
          phone_notice_ = "This Mac already has a paired phone.";
          return;
        }
        if (action == "trust") {
          try {
            if (std::strlen(password_saved_) != 6) throw std::runtime_error("Registration missing");
            trusted_devices_->Add(*state.verified);
            state.remember = true;
          } catch (...) {
            phone_notice_ = "Couldn’t save pairing. Try again or connect just once.";
            return;
          }
        } else if (config_center_->IsTrustedDevicesOnly() && !state.IsTrusted(trusted_devices_.get())) {
          phone_notice_ = "This Mac requires a trusted phone.";
          return;
        }
        state.approved = true;
      }
      break;
    }
  }
}

void GuiApplication::SyncRelay() {
  auto& main = ui_->main;
  using Clock = std::chrono::steady_clock;
  const auto now = Clock::now();
  if (now >= relay_probe_) {
    relay_probe_ = now + std::chrono::seconds(2);
    main->set_relay_installed(ChatGPTInstalled());
    if (!active_nonce_.empty() && SkydiveRunning()) skydive_status_ = "Running";
  }
  std::string pending, active, name, controller;
  {
    std::lock_guard lock(controller_trust_mutex_);
    for (const auto& [id,state] : controller_trust_) {
      if (state.invalid || state.closing || !state.verified) continue;
      if (state.pending && !state.scan_key.empty()) pending = state.nonce;
      else if (state.approved && !state.pending) {
        active = state.nonce;
        controller = id;
      }
      else continue;
      name = state.verified->name + " · " +
          TrustedDevices::Fingerprint(state.verified->public_key).substr(0,8);
      break;
    }
  }
  if (!pending.empty() && pending_nonce_ != pending) {
    phone_notice_.clear();
    ShowMainWindow();
  }
  pending_nonce_ = pending;
  if (active != active_nonce_) {
    const bool restored = SwitchPhoneInput(true);
    phone_route_.BeginSession();
    active_nonce_ = active;
    phone_notice_.clear();
    skydive_status_ = "Open when you need it";
    retry_skydive_ = {};
    if (!active.empty()) {
      pairing_ = false;
      scan_window_ = {};
      if (auto_skydive_) {
        RequestSkydive();
        if (skydive_status_ == "Starting ChatGPT…") retry_skydive_ = now + std::chrono::seconds(4);
      }
    } else phone_notice_ = "Session ended. Phone audio is off.";
    if (!restored) phone_notice_ = "Choose your previous input in Sound settings.";
  }
  if (retry_skydive_ != Clock::time_point{} && now >= retry_skydive_) {
    retry_skydive_ = {};
    if (!active.empty() && auto_skydive_) RequestSkydive();
  }
  bool sharing = false, fresh = false;
  if (!controller.empty()) {
    std::lock_guard lock(incoming_microphone_mutex_);
    sharing = incoming_microphone_controller_ == controller;
    fresh = sharing && virtual_microphone_.HasRecentAudio();
  }
  if (phone_route_.ShouldSelect(!active.empty(), fresh, mac_phone_input_selected_)) {
    if (!SwitchPhoneInput(false)) phone_notice_ = "Couldn’t switch the Mac input. Choose Use phone to retry.";
  }
  if (input_switched_ && !mac_phone_input_selected_) {
    // The user selected another device. Do not switch it back on the next packet.
    input_switched_ = false;
    phone_route_.ManualChoice();
  }
  main->set_phone_sharing(fresh);
  main->set_relay_waiting_audio(sharing && !fresh);
  main->set_relay_auto_input(phone_route_.Automatic());
  if (pairing_ && (!mac_screen_recording_permission_granted_ || !signal_connected_)) {
    pairing_ = false;
    phone_notice_ = "Sharing paused. Check screen access and your connection.";
  }
  if (pairing_ && !scan_window_.id.empty() && !scan_window_.Remaining()) RelayAction("pair");
  if (pairing_ && scan_window_.id.empty() && now >= invite_deadline_) {
    pairing_ = false;
    phone_notice_ = "Couldn’t get a code. Check the network and try again.";
  }
  if (pairing_ && scan_window_.id.empty()) {
    TemporaryPassword invite;
    {
      std::lock_guard lock(cloud_invite_.mutex);
      if (cloud_invite_.confirmed && cloud_invite_.request.empty()) invite = cloud_invite_.active;
    }
    if (invite.id != pairing_id_ && invite.remaining_uses == 1 && invite.Remaining() && invite.code.size() == 8) {
      pairing_id_ = invite.id;
      try {
        const auto ttl = std::chrono::seconds(std::min(120,invite.Remaining()));
        const auto wall = TemporaryPassword::WallClock::now()+ttl;
        scan_window_ = {invite.id,TrustedDevices::Nonce(),now+ttl,wall,1};
        const auto expiry = std::chrono::duration_cast<std::chrono::seconds>(wall.time_since_epoch()).count();
        std::string host = GetHostName();
        if (host.empty() || host.size() > 64) host = "Mac";
        const auto data = std::string("SKY1|") + client_id_ + "|" + invite.code + "|" +
            std::to_string(expiry) + "|" + trusted_devices_->PublicKey() + "|" +
            scan_window_.code + "|" + skydrive::Hex(host);
        unsigned side = 0;
        const auto rgba = MakePairingQR(data,side);
        if (rgba.empty()) throw std::runtime_error("QR unavailable");
        slint::SharedPixelBuffer<slint::Rgba8Pixel> pixels(side,side);
        std::memcpy(pixels.begin(),rgba.data(),rgba.size());
        main->set_relay_code(slint::Image(std::move(pixels)));
      } catch (...) {
        pairing_ = false;
        phone_notice_ = "Unable to create a code. Try again.";
      }
    }
  }
  if (!pairing_) {
    scan_window_ = {};
    if (main->get_relay_seconds()) main->set_relay_code({});
  }
  main->set_relay_seconds(scan_window_.Remaining());
  std::string stage = !active.empty() ? "live" : !pending.empty() ? "approve" : pairing_ ? "pair" : "setup";
  if (stage == "setup" && trusted_devices_) {
    const auto phones = trusted_devices_->List();
    if (phones.size() == 1) {
      stage = "paired";
      name = phones.front().name.empty() ? "Phone" : phones.front().name;
    } else if (!phones.empty()) {
      stage = "review";
    }
  }
  main->set_relay_stage(UiText(stage));
  main->set_relay_device(UiText(name));
  main->set_relay_notice(UiText(phone_notice_));
  main->set_relay_skydive(UiText(skydive_status_));
  main->set_relay_switched(input_switched_);
  main->set_relay_auto(auto_skydive_);
  main->set_relay_level(virtual_microphone_.Level());
}
