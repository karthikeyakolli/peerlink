#ifndef RUNNER_WINDOWS_SCREEN_CAST_H_
#define RUNNER_WINDOWS_SCREEN_CAST_H_

#include <flutter/encodable_value.h>

#include <atomic>
#include <cstdint>
#include <mutex>
#include <string>
#include <thread>

// Lightweight, zero-dependency Windows LAN Screen Cast server.
// Captures the primary desktop via Win32 GDI + GDI+ JPEG encoder and serves a
// token-protected MJPEG stream viewable in any phone browser, Smart TV, or VLC.
class WindowsScreenCastServer {
 public:
  WindowsScreenCastServer();
  ~WindowsScreenCastServer();

  bool Start(int port = 8790);
  void Stop();

  bool IsRunning() const { return running_.load(); }
  flutter::EncodableMap GetStatusEncodable() const;

 private:
  void AcceptLoop();
  void HandleClient(uintptr_t client_socket);
  bool CapturePrimaryScreenJpeg(std::string* out_jpeg, int quality = 65);
  static bool ConstantTimeEquals(const std::string& a, const std::string& b);
  static std::string GenerateHexToken(size_t bytes);
  static std::string DetectBestLanIp();

  std::atomic<bool> running_{false};
  std::atomic<int> active_viewers_{0};
  std::atomic<uint64_t> frames_sent_{0};
  int port_{8790};
  uintptr_t listen_socket_{~static_cast<uintptr_t>(0)};
  std::string token_;
  std::string lan_ip_;
  mutable std::mutex state_mutex_;
  std::string last_error_;
  std::thread accept_thread_;
  ULONG_PTR gdiplus_token_{0};
};

#endif  // RUNNER_WINDOWS_SCREEN_CAST_H_
