#ifndef RUNNER_WINDOWS_MESH_BRIDGE_H_
#define RUNNER_WINDOWS_MESH_BRIDGE_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/event_channel.h>
#include <flutter/event_sink.h>
#include <flutter/method_channel.h>

#include <memory>
#include <mutex>
#include <string>

// Honest Windows BLE Mesh runtime contract bridge (org.peerlink/mesh).
// Exposes real local Windows device identity, Bluetooth radio status, and
// lifecycle toggles without fabricating peers or claiming unverified Bitchat
// Noise XX compatibility on Windows.
class WindowsMeshBridge {
 public:
  explicit WindowsMeshBridge(flutter::BinaryMessenger* messenger);
  ~WindowsMeshBridge();

  void Dispose();

 private:
  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  flutter::EncodableMap BuildStatusMap();
  bool IsBluetoothRadioPresent();
  std::string ResolveLocalName();
  void EmitStatus();

  flutter::BinaryMessenger* messenger_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> method_channel_;
  std::unique_ptr<flutter::EventChannel<flutter::EncodableValue>> event_channel_;
  std::unique_ptr<flutter::EventSink<flutter::EncodableValue>> event_sink_;
  std::mutex sink_mutex_;

  bool running_ = false;
  bool visible_ = true;
  bool relay_enabled_ = false;
  bool bitchat_interop_ = false;  // Truthful: full C++/WinRT Noise XX GATT not yet verified on Windows
};

#endif  // RUNNER_WINDOWS_MESH_BRIDGE_H_
