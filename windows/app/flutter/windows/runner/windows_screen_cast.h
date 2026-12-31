#ifndef RUNNER_WINDOWS_SCREEN_CAST_H_
#define RUNNER_WINDOWS_SCREEN_CAST_H_

#include <flutter/encodable_value.h>

#include <atomic>
#include <chrono>
#include <cstdint>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

// Lightweight, zero-dependency Windows LAN Screen Cast server.
// Captures the primary desktop via Win32 GDI + GDI+ JPEG encoder and serves a
// token-protected MJPEG stream viewable in any phone browser, Smart TV, or VLC.
class WindowsScreenCastServer {
 public:
  static constexpr int kMaxViewers = 8;

  WindowsScreenCastServer();
  ~WindowsScreenCastServer();

  bool Start(int port = 8790);
  void Stop();

  bool IsRunning() const { return running_.load(); }
  flutter::EncodableMap GetStatusEncodable() const;

 private:
  struct ClientThreadEntry {
    std::thread thread;
    std::shared_ptr<std::atomic<bool>> done;
  };

  void AcceptLoop();
  void HandleClient(uintptr_t client_socket);
  void ReapFinishedClientsLocked();
  bool CapturePrimaryScreenJpeg(std::string* out_jpeg, int quality = 65);
  bool GetCachedOrCaptureJpeg(std::string* out_jpeg, int quality = 60);
  static bool ConstantTimeEquals(const std::string& a, const std::string& b);
  static std::string GenerateHexToken(size_t bytes);
  static std::string DetectBestLanIp();
  static bool SendAll(uintptr_t sock, const char* data, size_t len);

  std::mutex lifecycle_mutex_;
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
  std::mutex clients_mutex_;
  std::vector<uintptr_t> active_client_sockets_;
  std::vector<ClientThreadEntry> client_threads_;
  std::mutex frame_cache_mutex_;
  std::string cached_jpeg_;
  std::chrono::steady_clock::time_point cached_frame_time_{};
  ULONG_PTR gdiplus_token_{0};
};

#endif  // RUNNER_WINDOWS_SCREEN_CAST_H_
