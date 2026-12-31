#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <winsock2.h>
#include <ws2bth.h>
#include <bluetoothapis.h>
#include <mmsystem.h>

#include "windows_mesh_bridge.h"

#include <flutter/event_stream_handler_functions.h>
#include <flutter/standard_method_codec.h>

namespace {
std::string WideToUtf8(const std::wstring& wide) {
  if (wide.empty()) return {};
  int sz = WideCharToMultiByte(CP_UTF8, 0, wide.c_str(), -1, nullptr, 0, nullptr, nullptr);
  if (sz <= 1) return {};
  std::string out(sz - 1, '\0');
  WideCharToMultiByte(CP_UTF8, 0, wide.c_str(), -1, out.data(), sz, nullptr, nullptr);
  return out;
}
}  // namespace

WindowsMeshBridge::WindowsMeshBridge(flutter::BinaryMessenger* messenger)
    : messenger_(messenger) {
  method_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          messenger_, "org.peerlink/mesh",
          &flutter::StandardMethodCodec::GetInstance());
  method_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
        HandleMethodCall(call, std::move(result));
      });

  event_channel_ =
      std::make_unique<flutter::EventChannel<flutter::EncodableValue>>(
          messenger_, "org.peerlink/mesh_events",
          &flutter::StandardMethodCodec::GetInstance());
  event_channel_->SetStreamHandler(
      std::make_unique<flutter::StreamHandlerFunctions<flutter::EncodableValue>>(
          [this](const flutter::EncodableValue*,
                 std::unique_ptr<flutter::EventSink<flutter::EncodableValue>>&& sink)
              -> std::unique_ptr<flutter::StreamHandlerError<flutter::EncodableValue>> {
            std::lock_guard<std::mutex> lock(sink_mutex_);
            event_sink_ = std::move(sink);
            return nullptr;
          },
          [this](const flutter::EncodableValue*)
              -> std::unique_ptr<flutter::StreamHandlerError<flutter::EncodableValue>> {
            std::lock_guard<std::mutex> lock(sink_mutex_);
            event_sink_.reset();
            return nullptr;
          }));
}

WindowsMeshBridge::~WindowsMeshBridge() { Dispose(); }

void WindowsMeshBridge::Dispose() {
  {
    std::lock_guard<std::mutex> lock(sink_mutex_);
    event_sink_.reset();
  }
  if (method_channel_) method_channel_->SetMethodCallHandler(nullptr);
  if (event_channel_) event_channel_->SetStreamHandler(nullptr);
}

bool WindowsMeshBridge::IsBluetoothRadioPresent() {
  BLUETOOTH_FIND_RADIO_PARAMS params{sizeof(BLUETOOTH_FIND_RADIO_PARAMS)};
  HANDLE radio = nullptr;
  HBLUETOOTH_RADIO_FIND h = BluetoothFindFirstRadio(&params, &radio);
  if (!h) return false;
  CloseHandle(radio);
  BluetoothFindRadioClose(h);
  return true;
}

std::string WindowsMeshBridge::ResolveLocalName() {
  wchar_t host[MAX_COMPUTERNAME_LENGTH + 1]{};
  DWORD sz = MAX_COMPUTERNAME_LENGTH + 1;
  if (GetComputerNameW(host, &sz)) {
    return WideToUtf8(host);
  }
  return "Windows PC";
}

flutter::EncodableMap WindowsMeshBridge::BuildStatusMap() {
  const bool has_radio = IsBluetoothRadioPresent();
  const bool has_mic = waveInGetNumDevs() > 0;
  const bool has_speaker = waveOutGetNumDevs() > 0;
  flutter::EncodableMap m;
  m[flutter::EncodableValue("state")] = flutter::EncodableValue(
      !has_radio ? "BLUETOOTH_UNAVAILABLE" : (running_ ? "READY_CLASSIC_ONLY" : "STOPPED"));
  m[flutter::EncodableValue("isRunning")] = flutter::EncodableValue(running_);
  m[flutter::EncodableValue("hasMic")] = flutter::EncodableValue(has_mic);
  m[flutter::EncodableValue("hasSpeaker")] = flutter::EncodableValue(has_speaker);
  m[flutter::EncodableValue("isVisible")] = flutter::EncodableValue(visible_);
  m[flutter::EncodableValue("isRelayEnabled")] = flutter::EncodableValue(relay_enabled_);
  m[flutter::EncodableValue("isBitchatInteropEnabled")] = flutter::EncodableValue(bitchat_interop_);
  m[flutter::EncodableValue("localDisplayName")] = flutter::EncodableValue(ResolveLocalName());
  m[flutter::EncodableValue("bitchatPeerId")] = flutter::EncodableValue("");
  m[flutter::EncodableValue("noiseFingerprint")] = flutter::EncodableValue("");
  m[flutter::EncodableValue("outboxCount")] = flutter::EncodableValue(0);
  return m;
}

void WindowsMeshBridge::EmitStatus() {
  flutter::EncodableMap evt = BuildStatusMap();
  evt[flutter::EncodableValue("type")] = flutter::EncodableValue("meshStatus");
  std::lock_guard<std::mutex> lock(sink_mutex_);
  if (event_sink_) {
    event_sink_->Success(flutter::EncodableValue(evt));
  }
}

void WindowsMeshBridge::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const auto& method = call.method_name();
  if (method == "getStatus") {
    result->Success(flutter::EncodableValue(BuildStatusMap()));
  } else if (method == "startMesh") {
    running_ = IsBluetoothRadioPresent();
    EmitStatus();
    result->Success(flutter::EncodableValue(BuildStatusMap()));
  } else if (method == "stopMesh") {
    running_ = false;
    EmitStatus();
    result->Success(flutter::EncodableValue(BuildStatusMap()));
  } else if (method == "setVisibility") {
    if (const auto* args = std::get_if<flutter::EncodableMap>(call.arguments())) {
      auto it = args->find(flutter::EncodableValue("visible"));
      if (it != args->end()) {
        if (const auto* b = std::get_if<bool>(&it->second)) visible_ = *b;
      }
    }
    EmitStatus();
    result->Success(flutter::EncodableValue(BuildStatusMap()));
  } else if (method == "setRelayEnabled") {
    if (const auto* args = std::get_if<flutter::EncodableMap>(call.arguments())) {
      auto it = args->find(flutter::EncodableValue("enabled"));
      if (it != args->end()) {
        if (const auto* b = std::get_if<bool>(&it->second)) relay_enabled_ = *b;
      }
    }
    EmitStatus();
    result->Success(flutter::EncodableValue(BuildStatusMap()));
  } else if (method == "setBitchatInteropEnabled") {
    // Truthful: full C++/WinRT Noise XX + dual-GATT server is not verified on Windows yet.
    bitchat_interop_ = false;
    EmitStatus();
    result->Success(flutter::EncodableValue(BuildStatusMap()));
  } else if (method == "getPeers" || method == "getConversations" ||
             method == "getMessages") {
    result->Success(flutter::EncodableValue(flutter::EncodableList{}));
  } else if (method == "connectPeer") {
    result->Success(flutter::EncodableValue(false));
  } else if (method == "disconnectPeer" || method == "markConversationRead") {
    result->Success(flutter::EncodableValue());
  } else {
    result->NotImplemented();
  }
}
