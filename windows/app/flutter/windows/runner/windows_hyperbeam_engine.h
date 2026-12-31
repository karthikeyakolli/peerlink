#ifndef RUNNER_WINDOWS_HYPERBEAM_ENGINE_H_
#define RUNNER_WINDOWS_HYPERBEAM_ENGINE_H_

#include <atomic>
#include <cstdint>
#include <memory>
#include <mutex>
#include <string>
#include <vector>

struct HyperBeamStatus {
  bool running = false;
  int port = 8766;
  std::string save_dir;
  int active_transfers = 0;
  uint64_t bytes_sent = 0;
  uint64_t bytes_received = 0;
  bool encrypted_capable = true;
  bool crypto_self_test_ok = false;
  std::string last_error;
};

// Native Win32/Winsock2 PLHB/1 HyperBeam Transfer Engine.
// Deliberately keeps <winsock2.h> and <windows.h> out of this header so it can
// be safely included alongside Flutter runner headers without winsock.h
// redefinition conflicts.
class WindowsHyperBeamEngine {
 public:
  static constexpr uint8_t kMagic0 = 0x50;  // 'P'
  static constexpr uint8_t kMagic1 = 0x4C;  // 'L'
  static constexpr uint8_t kVersion = 0x01;
  static constexpr size_t kHeaderSize = 16;
  static constexpr uint32_t kMaxPayloadBytes = 16 * 1024 * 1024;
  static constexpr int kDefaultPort = 8766;
  static constexpr int kSocketBufferBytes = 4 * 1024 * 1024;

  static constexpr uint32_t kChunk256Kb = 256 * 1024;
  static constexpr uint32_t kChunk2Mb = 2 * 1024 * 1024;
  static constexpr uint32_t kChunk4Mb = 4 * 1024 * 1024;
  static constexpr size_t kMaxWorkerThreads = 16;

  enum class FrameType : uint8_t {
    kHello = 0x01,
    kManifest = 0x02,
    kAccept = 0x03,
    kChunkData = 0x04,
    kChunkAck = 0x05,
    kCancelFile = 0x06,
    kCancelAll = 0x07,
    kLinkProbe = 0x08,
    kComplete = 0x09,
  };

  struct Frame {
    FrameType type = FrameType::kHello;
    uint64_t nonce = 0;
    std::vector<uint8_t> payload;
  };

  WindowsHyperBeamEngine();
  ~WindowsHyperBeamEngine();

  WindowsHyperBeamEngine(const WindowsHyperBeamEngine&) = delete;
  WindowsHyperBeamEngine& operator=(const WindowsHyperBeamEngine&) = delete;

  // PLHB/1 16-byte big-endian frame codec helpers.
  static std::vector<uint8_t> EncodeFrame(const Frame& frame);
  static bool DecodeHeader(const uint8_t header[kHeaderSize],
                           FrameType* out_type,
                           uint32_t* out_payload_len,
                           uint64_t* out_nonce);
  static uint32_t AdaptiveChunkSize(uint64_t file_size_bytes);
  static bool SanitizeFilename(const std::string& raw_name,
                               std::string* out_safe_name);

  // Lifecycle & transfer API.
  bool StartServer(int port, const std::string& save_dir);
  void StopServer();
  bool SendFile(const std::string& host, int port, const std::string& file_path);
  HyperBeamStatus GetStatus() const;
  void Dispose();

 private:
  struct TransferSession;
  struct RuntimeState;

  void StopServerLocked();
  void AcceptLoop(uintptr_t listen_sock, std::string save_dir);
  void HandleClient(uintptr_t client_sock, std::string save_dir);
  void SendFileWorker(std::string host, int port, std::string file_path);
  void SetLastError(const std::string& error);
  bool EnsureWsaInitialized();
  void ClearActiveSession();
  void RegisterActiveSocket(uintptr_t sock);
  void CloseActiveSocket(uintptr_t sock);

  std::mutex lifecycle_mutex_;
  mutable std::mutex state_mutex_;
  std::unique_ptr<RuntimeState> runtime_;
  uintptr_t listen_socket_ = static_cast<uintptr_t>(~0ULL);
  std::shared_ptr<TransferSession> active_session_;
  bool wsa_initialized_ = false;
  bool server_running_ = false;
  int server_port_ = kDefaultPort;
  std::string save_dir_;
  std::string last_error_;

  std::atomic<bool> disposed_{false};
  std::atomic<int> active_transfers_{0};
  std::atomic<uint64_t> bytes_sent_{0};
  std::atomic<uint64_t> bytes_received_{0};
  bool crypto_self_test_ok_ = false;
};

#endif  // RUNNER_WINDOWS_HYPERBEAM_ENGINE_H_
