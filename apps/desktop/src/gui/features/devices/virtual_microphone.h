/*
 * @Author: DI JUNKUN
 * @Date: 2026-12-02
 * Copyright (c) 2026 by DI JUNKUN, All Rights Reserved.
 */

#ifndef _VIRTUAL_MICROPHONE_H_
#define _VIRTUAL_MICROPHONE_H_

#include <atomic>
#include <chrono>
#include <cstddef>
#include <cstdint>
#include <memory>
#include <mutex>

struct SDL_AudioStream;

namespace crossdesk {

// Feeds decoded 48 kHz, mono, signed 16-bit PCM into the playback side
// of the host's virtual cable. Other applications record its capture side.
class VirtualMicrophone {
 public:
  VirtualMicrophone();
  ~VirtualMicrophone();

#ifdef _WIN32
  static bool HasCableEndpoint();
#endif
#if defined(_WIN32) || defined(__APPLE__)
  // The controller can still be waiting for permission after Open succeeds.
  bool HasRecentAudio() const {
    return IsReceiving() && NowMs() - last_packet_ms_.load(std::memory_order_relaxed) < 1500;
  }
  int Level() const {
    if (!IsReceiving()) return 0;
    if (NowMs() - last_packet_ms_.load(std::memory_order_relaxed) > 500) return 0;
    return level_.load(std::memory_order_relaxed);
  }
  bool IsReceiving() const { return receiving_.load(std::memory_order_relaxed); }
#endif
  bool Open();
  bool Push(const void* pcm, std::size_t bytes);
  bool DeviceRemoved(std::uint32_t device);
  void Close();

 private:
#if defined(_WIN32) || defined(__APPLE__)
  static std::int64_t NowMs() {
    return std::chrono::duration_cast<std::chrono::milliseconds>(
        std::chrono::steady_clock::now().time_since_epoch()).count();
  }
  std::atomic<std::int64_t> last_packet_ms_{0};
  std::atomic<int> level_{0};
  std::atomic<bool> receiving_{false};
#endif
  std::mutex mutex_;
#if defined(__linux__) && !defined(__OHOS__)
  struct PulseCable;
  std::unique_ptr<PulseCable> cable_;
#else
  void CloseLocked();
  SDL_AudioStream* stream_ = nullptr;
  std::uint32_t physical_device_ = 0;
  std::uint32_t logical_device_ = 0;
#endif
};

}  // namespace crossdesk

#endif
