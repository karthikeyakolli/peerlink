#ifndef RUNNER_WINDOWS_BLUETOOTH_BRIDGE_H_
#define RUNNER_WINDOWS_BLUETOOTH_BRIDGE_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/event_channel.h>
#include <flutter/event_sink.h>
#include <flutter/method_channel.h>

#include <atomic>
#include <condition_variable>
#include <cstdint>
#include <functional>
#include <memory>
#include <mutex>
#include <queue>
#include <string>
#include <thread>
#include <vector>

// Real Windows Bluetooth Classic (RFCOMM) bridge matching AndroidBluetoothBridge.kt:
//   Service UUID: 8c7f3e90-7d4b-4a12-9b1e-0f5a3e2c1d01
//   Wire frame:   [1 byte type][4 byte big-endian length][payload]
class WindowsBluetoothBridge {
 public:
  using NotificationCallback = std::function<void(
      const std::string& title, const std::string& body,
      const std::string& conversation_id)>;
  using PostUiCallback = std::function<void()>;

  explicit WindowsBluetoothBridge(flutter::BinaryMessenger* messenger);
  ~WindowsBluetoothBridge();

  void SetNotificationCallback(NotificationCallback cb) {
    notification_cb_ = std::move(cb);
  }
  void SetUiPostCallback(PostUiCallback cb) {
    post_ui_cb_ = std::move(cb);
  }
  // Called strictly on the main Win32 UI thread to flush queued BT events.
  void DrainPendingUiTasks();
  void StartServerIfAvailable();
  void Dispose();

 private:
  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  bool IsRadioAvailable();
  bool IsRadioEnabled();
  std::string ResolveLocalDeviceName();
  flutter::EncodableList QueryBluetoothDevices(bool paired_only);

  void StartRfcommServer();
  void ConnectToDevice(const std::string& address_str);
  void ReadSocketLoop(uintptr_t sock, std::string peer_id, std::string peer_name);
  bool WriteFrame(uint8_t frame_type, const std::string& payload);
  void StartVoiceLoop();
  void StopVoiceLoop();
  void PlayIncomingPcm(const char* data, size_t len);
  void CloseActiveSocket(uintptr_t expected_sock = static_cast<uintptr_t>(~0ULL));
  void EmitEvent(const flutter::EncodableMap& event);
  void TrackThread(std::function<void()> fn);
  void ReapFinishedThreadsLocked();

  static std::string BthAddrToString(uint64_t addr);
  static bool ParseBthAddr(const std::string& str, uint64_t* out);
  static bool IsChatCapableDevice(const std::string& name, unsigned long class_of_device);
  static std::string WideToUtf8(const std::wstring& wide);
  static std::wstring Utf8ToWide(const std::string& utf8);

  flutter::BinaryMessenger* messenger_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> method_channel_;
  std::unique_ptr<flutter::EventChannel<flutter::EncodableValue>> event_channel_;
  std::unique_ptr<flutter::EventSink<flutter::EncodableValue>> event_sink_;
  std::mutex sink_mutex_;

  std::mutex socket_mutex_;
  uintptr_t server_socket_ = static_cast<uintptr_t>(~0ULL);
  uintptr_t active_socket_ = static_cast<uintptr_t>(~0ULL);
  std::string connected_address_;
  std::string connected_name_;

  std::atomic<bool> wsa_ready_{false};
  std::atomic<bool> server_running_{false};
  std::atomic<bool> disposed_{false};
  std::atomic<bool> voice_running_{false};
  std::atomic<bool> muted_{false};
  std::mutex wave_out_mutex_;
  std::condition_variable wave_out_cv_;
  int pending_wave_out_ = 0;
  void* wave_out_ = nullptr;
  struct TrackedThread {
    std::thread thread;
    std::shared_ptr<std::atomic<bool>> done;
  };
  std::mutex threads_mutex_;
  std::vector<TrackedThread> threads_;
  NotificationCallback notification_cb_;
  PostUiCallback post_ui_cb_;
  std::mutex ui_queue_mutex_;
  std::queue<std::function<void()>> ui_queue_;
};

#endif  // RUNNER_WINDOWS_BLUETOOTH_BRIDGE_H_
