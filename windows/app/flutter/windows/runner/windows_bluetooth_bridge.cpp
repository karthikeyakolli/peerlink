#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <winsock2.h>
#include <ws2bth.h>
#include <bluetoothapis.h>
#include <mmsystem.h>
#include <shellapi.h>

#include "windows_bluetooth_bridge.h"

#include <flutter/event_stream_handler_functions.h>
#include <flutter/standard_method_codec.h>

#include <algorithm>
#include <cctype>
#include <cmath>
#include <cstdio>
#include <thread>
#include <vector>

namespace {
// Exact same RFCOMM service UUID as AndroidBluetoothBridge.kt
// {8c7f3e90-7d4b-4a12-9b1e-0f5a3e2c1d01}
constexpr GUID kPeerLinkBtServiceGuid = {
    0x8c7f3e90,
    0x7d4b,
    0x4a12,
    {0x9b, 0x1e, 0x0f, 0x5a, 0x3e, 0x2c, 0x1d, 0x01}};

constexpr uint8_t kFrameJson = 1;
constexpr uint8_t kFramePcm = 2;
constexpr uint8_t kFramePlv1 = 3;
constexpr uint32_t kMaxFrameBytes = 1024 * 1024;  // 1 MB safety cap
constexpr DWORD kSampleRate = 16000;
constexpr size_t kPcmChunkBytes = 640;  // 20 ms @ 16 kHz 16-bit mono
constexpr DWORD kRfcommTimeoutMs = 30000;

void ApplyRfcommTimeouts(SOCKET sock) {
  DWORD timeout_ms = kRfcommTimeoutMs;
  setsockopt(sock, SOL_SOCKET, SO_RCVTIMEO,
             reinterpret_cast<const char*>(&timeout_ms), sizeof(timeout_ms));
  setsockopt(sock, SOL_SOCKET, SO_SNDTIMEO,
             reinterpret_cast<const char*>(&timeout_ms), sizeof(timeout_ms));
}

bool SendAllBytes(SOCKET sock, const char* data, size_t len) {
  size_t sent = 0;
  while (sent < len) {
    int n = send(sock, data + sent, static_cast<int>(len - sent), 0);
    if (n <= 0) return false;
    sent += static_cast<size_t>(n);
  }
  return true;
}

std::string ToLowerAscii(std::string s) {
  std::transform(s.begin(), s.end(), s.begin(),
                 [](unsigned char c) { return static_cast<char>(std::tolower(c)); });
  return s;
}

bool RecvExact(SOCKET sock, char* buf, size_t len) {
  size_t total = 0;
  while (total < len) {
    int n = recv(sock, buf + total, static_cast<int>(len - total), 0);
    if (n <= 0) return false;
    total += static_cast<size_t>(n);
  }
  return true;
}

std::string JsonEscape(const std::string& s) {
  std::string out;
  out.reserve(s.size() + 8);
  for (char c : s) {
    switch (c) {
      case '"': out += "\\\""; break;
      case '\\': out += "\\\\"; break;
      case '\n': out += "\\n"; break;
      case '\r': out += "\\r"; break;
      case '\t': out += "\\t"; break;
      default: out.push_back(c); break;
    }
  }
  return out;
}

// Lightweight JSON string field extractor (avoids external JSON dependency)
std::string ExtractJsonString(const std::string& json, const std::string& key) {
  const std::string needle = "\"" + key + "\"";
  size_t pos = json.find(needle);
  if (pos == std::string::npos) return {};
  pos = json.find(':', pos + needle.size());
  if (pos == std::string::npos) return {};
  pos = json.find('"', pos + 1);
  if (pos == std::string::npos) return {};
  std::string out;
  for (size_t i = pos + 1; i < json.size(); ++i) {
    if (json[i] == '\\' && i + 1 < json.size()) {
      char next = json[++i];
      if (next == 'n') out.push_back('\n');
      else if (next == 'r') out.push_back('\r');
      else if (next == 't') out.push_back('\t');
      else out.push_back(next);
    } else if (json[i] == '"') {
      break;
    } else {
      out.push_back(json[i]);
    }
  }
  return out;
}
}  // namespace

WindowsBluetoothBridge::WindowsBluetoothBridge(flutter::BinaryMessenger* messenger)
    : messenger_(messenger) {
  WSADATA wsa_data{};
  if (WSAStartup(MAKEWORD(2, 2), &wsa_data) == 0) {
    wsa_ready_.store(true);
  }

  method_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          messenger_, "org.peerlink/bluetooth",
          &flutter::StandardMethodCodec::GetInstance());
  method_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
        HandleMethodCall(call, std::move(result));
      });

  event_channel_ =
      std::make_unique<flutter::EventChannel<flutter::EncodableValue>>(
          messenger_, "org.peerlink/bluetooth/events",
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

  StartServerIfAvailable();
}

WindowsBluetoothBridge::~WindowsBluetoothBridge() { Dispose(); }

void WindowsBluetoothBridge::StartServerIfAvailable() {
  if (IsRadioEnabled()) {
    StartRfcommServer();
  }
}

void WindowsBluetoothBridge::ReapFinishedThreadsLocked() {
  auto it = threads_.begin();
  while (it != threads_.end()) {
    if (it->done && it->done->load()) {
      if (it->thread.joinable() &&
          it->thread.get_id() != std::this_thread::get_id()) {
        it->thread.join();
      }
      it = threads_.erase(it);
    } else {
      ++it;
    }
  }
}

void WindowsBluetoothBridge::TrackThread(std::function<void()> fn) {
  if (disposed_.load()) return;
  auto done = std::make_shared<std::atomic<bool>>(false);
  std::lock_guard<std::mutex> lock(threads_mutex_);
  ReapFinishedThreadsLocked();
  if (disposed_.load()) return;
  threads_.push_back(TrackedThread{
      std::thread([fn = std::move(fn), done]() mutable {
        fn();
        done->store(true);
      }),
      done});
}

void WindowsBluetoothBridge::Dispose() {
  if (disposed_.exchange(true)) return;
  server_running_.store(false);
  voice_running_.store(false);
  {
    std::lock_guard<std::mutex> lock(socket_mutex_);
    if (active_socket_ != INVALID_SOCKET) {
      shutdown(active_socket_, SD_BOTH);
      closesocket(active_socket_);
      active_socket_ = INVALID_SOCKET;
    }
    if (server_socket_ != INVALID_SOCKET) {
      shutdown(server_socket_, SD_BOTH);
      closesocket(server_socket_);
      server_socket_ = INVALID_SOCKET;
    }
    connected_address_.clear();
    connected_name_.clear();
  }
  std::vector<std::thread> to_join;
  {
    std::lock_guard<std::mutex> lock(threads_mutex_);
    for (auto& entry : threads_) {
      if (entry.thread.joinable()) {
        to_join.push_back(std::move(entry.thread));
      }
    }
    threads_.clear();
  }
  for (auto& t : to_join) {
    if (t.joinable() && t.get_id() != std::this_thread::get_id()) {
      t.join();
    }
  }
  StopVoiceLoop();
  {
    std::lock_guard<std::mutex> lock(sink_mutex_);
    event_sink_.reset();
  }
  if (method_channel_) method_channel_->SetMethodCallHandler(nullptr);
  if (event_channel_) event_channel_->SetStreamHandler(nullptr);
  if (wsa_ready_.exchange(false)) {
    WSACleanup();
  }
}

std::string WindowsBluetoothBridge::WideToUtf8(const std::wstring& wide) {
  if (wide.empty()) return {};
  int sz = WideCharToMultiByte(CP_UTF8, 0, wide.c_str(), -1, nullptr, 0, nullptr, nullptr);
  if (sz <= 1) return {};
  std::string out(sz - 1, '\0');
  WideCharToMultiByte(CP_UTF8, 0, wide.c_str(), -1, out.data(), sz, nullptr, nullptr);
  return out;
}

std::wstring WindowsBluetoothBridge::Utf8ToWide(const std::string& utf8) {
  if (utf8.empty()) return {};
  int sz = MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(), -1, nullptr, 0);
  if (sz <= 1) return {};
  std::wstring out(sz - 1, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(), -1, out.data(), sz);
  return out;
}

std::string WindowsBluetoothBridge::BthAddrToString(uint64_t addr) {
  char buf[32]{};
  std::snprintf(buf, sizeof(buf), "%02X:%02X:%02X:%02X:%02X:%02X",
                static_cast<unsigned>((addr >> 40) & 0xFF),
                static_cast<unsigned>((addr >> 32) & 0xFF),
                static_cast<unsigned>((addr >> 24) & 0xFF),
                static_cast<unsigned>((addr >> 16) & 0xFF),
                static_cast<unsigned>((addr >> 8) & 0xFF),
                static_cast<unsigned>(addr & 0xFF));
  return std::string(buf);
}

bool WindowsBluetoothBridge::ParseBthAddr(const std::string& str, uint64_t* out) {
  unsigned b[6]{};
  if (sscanf_s(str.c_str(), "%2x:%2x:%2x:%2x:%2x:%2x",
               &b[0], &b[1], &b[2], &b[3], &b[4], &b[5]) != 6) {
    return false;
  }
  BTH_ADDR addr = 0;
  for (int i = 0; i < 6; ++i) {
    addr = (addr << 8) | static_cast<BTH_ADDR>(b[i] & 0xFF);
  }
  *out = addr;
  return true;
}

bool WindowsBluetoothBridge::IsChatCapableDevice(const std::string& name,
                                                 unsigned long class_of_device) {
  const ULONG major = (class_of_device >> 8) & 0x1F;
  // Filter out audio/wearable/peripheral major classes (matches AndroidBluetoothBridge.kt)
  if (major == 0x04 || major == 0x05 || major == 0x07 || major == 0x08) {
    return false;
  }
  if (major == 0x01 || major == 0x02) {
    return true;  // Computer or Phone
  }
  const std::string lower = ToLowerAscii(name);
  static const char* kBlocked[] = {
      "airpod", "airdope", "buds", "earbud", "earphone", "headset", "headphone",
      "speaker", "soundbar", "neckband", "rockerz", "tws", "pods", "watch",
      "band", "fitbit", "keyboard", "mouse", "gamepad", "controller", "jbl",
      "bose", "marshall", "boat ", "boult", "noise ", "smart tv", "car audio"};
  for (const char* kw : kBlocked) {
    if (lower.find(kw) != std::string::npos) return false;
  }
  return true;
}

bool WindowsBluetoothBridge::IsRadioAvailable() {
  BLUETOOTH_FIND_RADIO_PARAMS params{sizeof(BLUETOOTH_FIND_RADIO_PARAMS)};
  HANDLE radio = nullptr;
  HBLUETOOTH_RADIO_FIND h = BluetoothFindFirstRadio(&params, &radio);
  if (!h) return false;
  CloseHandle(radio);
  BluetoothFindRadioClose(h);
  return true;
}

bool WindowsBluetoothBridge::IsRadioEnabled() {
  BLUETOOTH_FIND_RADIO_PARAMS params{sizeof(BLUETOOTH_FIND_RADIO_PARAMS)};
  HANDLE radio = nullptr;
  HBLUETOOTH_RADIO_FIND h = BluetoothFindFirstRadio(&params, &radio);
  if (!h) return false;
  BLUETOOTH_RADIO_INFO info{sizeof(BLUETOOTH_RADIO_INFO)};
  bool ok = BluetoothGetRadioInfo(radio, &info) == ERROR_SUCCESS;
  CloseHandle(radio);
  BluetoothFindRadioClose(h);
  return ok;
}

std::string WindowsBluetoothBridge::ResolveLocalDeviceName() {
  BLUETOOTH_FIND_RADIO_PARAMS params{sizeof(BLUETOOTH_FIND_RADIO_PARAMS)};
  HANDLE radio = nullptr;
  HBLUETOOTH_RADIO_FIND h = BluetoothFindFirstRadio(&params, &radio);
  if (h) {
    BLUETOOTH_RADIO_INFO info{sizeof(BLUETOOTH_RADIO_INFO)};
    if (BluetoothGetRadioInfo(radio, &info) == ERROR_SUCCESS && info.szName[0] != 0) {
      std::string name = WideToUtf8(info.szName);
      CloseHandle(radio);
      BluetoothFindRadioClose(h);
      if (!name.empty()) return name;
    } else {
      CloseHandle(radio);
      BluetoothFindRadioClose(h);
    }
  }
  wchar_t host[MAX_COMPUTERNAME_LENGTH + 1]{};
  DWORD sz = MAX_COMPUTERNAME_LENGTH + 1;
  if (GetComputerNameW(host, &sz)) {
    return WideToUtf8(host);
  }
  return "Windows PC";
}

flutter::EncodableList WindowsBluetoothBridge::QueryBluetoothDevices(bool paired_only) {
  flutter::EncodableList list;
  BLUETOOTH_DEVICE_SEARCH_PARAMS sp{};
  sp.dwSize = sizeof(BLUETOOTH_DEVICE_SEARCH_PARAMS);
  sp.fReturnAuthenticated = TRUE;
  sp.fReturnRemembered = TRUE;
  sp.fReturnUnknown = paired_only ? FALSE : TRUE;
  sp.fReturnConnected = TRUE;
  sp.fIssueInquiry = paired_only ? FALSE : TRUE;
  sp.cTimeoutMultiplier = 2;

  BLUETOOTH_DEVICE_INFO info{};
  info.dwSize = sizeof(BLUETOOTH_DEVICE_INFO);
  HBLUETOOTH_DEVICE_FIND h = BluetoothFindFirstDevice(&sp, &info);
  if (!h) return list;
  do {
    std::string name = WideToUtf8(info.szName);
    if (name.empty() || !IsChatCapableDevice(name, info.ulClassofDevice)) {
      continue;
    }
    std::string addr = BthAddrToString(info.Address.ullLong);
    flutter::EncodableMap map;
    map[flutter::EncodableValue("id")] = flutter::EncodableValue(addr);
    map[flutter::EncodableValue("name")] = flutter::EncodableValue(name);
    map[flutter::EncodableValue("address")] = flutter::EncodableValue(addr);
    map[flutter::EncodableValue("rssi")] = flutter::EncodableValue(-60);
    map[flutter::EncodableValue("isPaired")] = flutter::EncodableValue(info.fAuthenticated != FALSE);
    list.push_back(flutter::EncodableValue(map));
  } while (BluetoothFindNextDevice(h, &info));
  BluetoothFindDeviceClose(h);
  return list;
}

void WindowsBluetoothBridge::EmitEvent(const flutter::EncodableMap& event) {
  {
    std::lock_guard<std::mutex> lock(ui_queue_mutex_);
    ui_queue_.push([this, event]() {
      std::lock_guard<std::mutex> sink_lock(sink_mutex_);
      if (event_sink_) {
        event_sink_->Success(flutter::EncodableValue(event));
      }
    });
  }
  if (post_ui_cb_) {
    post_ui_cb_();
  } else {
    DrainPendingUiTasks();
  }
}

void WindowsBluetoothBridge::DrainPendingUiTasks() {
  std::queue<std::function<void()>> local;
  {
    std::lock_guard<std::mutex> lock(ui_queue_mutex_);
    std::swap(local, ui_queue_);
  }
  while (!local.empty()) {
    auto fn = std::move(local.front());
    local.pop();
    if (fn) fn();
  }
}

void WindowsBluetoothBridge::StartRfcommServer() {
  if (!wsa_ready_.load() || disposed_.load() || server_running_.exchange(true)) {
    return;
  }
  TrackThread([this]() {
    SOCKET listen_sock = socket(AF_BTH, SOCK_STREAM, BTHPROTO_RFCOMM);
    if (listen_sock == INVALID_SOCKET) {
      server_running_.store(false);
      return;
    }
    SOCKADDR_BTH sa{};
    sa.addressFamily = AF_BTH;
    sa.port = BT_PORT_ANY;
    if (bind(listen_sock, reinterpret_cast<SOCKADDR*>(&sa), sizeof(sa)) == SOCKET_ERROR) {
      closesocket(listen_sock);
      server_running_.store(false);
      return;
    }
    int sa_len = sizeof(sa);
    getsockname(listen_sock, reinterpret_cast<SOCKADDR*>(&sa), &sa_len);

    // Advertise PeerLink SPP UUID via WinSock SDP
    CSADDR_INFO cs{};
    cs.LocalAddr.lpSockaddr = reinterpret_cast<LPSOCKADDR>(&sa);
    cs.LocalAddr.iSockaddrLength = sizeof(sa);
    cs.iSocketType = SOCK_STREAM;
    cs.iProtocol = BTHPROTO_RFCOMM;

    WSAQUERYSETW qs{};
    qs.dwSize = sizeof(qs);
    qs.lpszServiceInstanceName = const_cast<LPWSTR>(L"PeerLinkBluetooth");
    qs.lpServiceClassId = const_cast<LPGUID>(&kPeerLinkBtServiceGuid);
    qs.dwNameSpace = NS_BTH;
    qs.dwNumberOfCsAddrs = 1;
    qs.lpcsaBuffer = &cs;
    WSASetServiceW(&qs, RNRSERVICE_REGISTER, 0);

    if (listen(listen_sock, 2) == SOCKET_ERROR) {
      WSASetServiceW(&qs, RNRSERVICE_DELETE, 0);
      closesocket(listen_sock);
      server_running_.store(false);
      return;
    }

    {
      std::lock_guard<std::mutex> lock(socket_mutex_);
      server_socket_ = listen_sock;
    }

    while (server_running_.load() && !disposed_.load()) {
      SOCKADDR_BTH client_sa{};
      int client_len = sizeof(client_sa);
      SOCKET client = accept(listen_sock, reinterpret_cast<SOCKADDR*>(&client_sa), &client_len);
      if (client == INVALID_SOCKET) break;
      ApplyRfcommTimeouts(client);

      std::string peer_addr = BthAddrToString(client_sa.btAddr);
      std::string peer_name = "Bluetooth Peer";
      {
        std::lock_guard<std::mutex> lock(socket_mutex_);
        if (active_socket_ != INVALID_SOCKET) {
          shutdown(active_socket_, SD_BOTH);
          closesocket(active_socket_);
        }
        active_socket_ = client;
        connected_address_ = peer_addr;
        connected_name_ = peer_name;
      }
      EmitEvent({
          {flutter::EncodableValue("event"), flutter::EncodableValue("connection")},
          {flutter::EncodableValue("state"), flutter::EncodableValue("connected")},
          {flutter::EncodableValue("id"), flutter::EncodableValue(peer_addr)},
          {flutter::EncodableValue("name"), flutter::EncodableValue(peer_name)},
      });
      ReadSocketLoop(client, peer_addr, peer_name);
    }

    WSASetServiceW(&qs, RNRSERVICE_DELETE, 0);
    std::lock_guard<std::mutex> lock(socket_mutex_);
    if (server_socket_ == listen_sock) {
      closesocket(server_socket_);
      server_socket_ = INVALID_SOCKET;
    }
    server_running_.store(false);
  });
}

void WindowsBluetoothBridge::ConnectToDevice(const std::string& address_str) {
  BTH_ADDR bth_addr = 0;
  if (!wsa_ready_.load() || disposed_.load() || !ParseBthAddr(address_str, &bth_addr)) {
    EmitEvent({
        {flutter::EncodableValue("event"), flutter::EncodableValue("error")},
        {flutter::EncodableValue("message"), flutter::EncodableValue("Invalid Bluetooth address")},
    });
    return;
  }
  TrackThread([this, bth_addr, address_str]() {
    SOCKET sock = socket(AF_BTH, SOCK_STREAM, BTHPROTO_RFCOMM);
    if (sock == INVALID_SOCKET) return;
    ApplyRfcommTimeouts(sock);
    SOCKADDR_BTH sa{};
    sa.addressFamily = AF_BTH;
    sa.btAddr = bth_addr;
    sa.serviceClassId = kPeerLinkBtServiceGuid;
    sa.port = 0;
    if (connect(sock, reinterpret_cast<SOCKADDR*>(&sa), sizeof(sa)) == SOCKET_ERROR) {
      // Fallback RFCOMM channel 1
      sa.serviceClassId = GUID{};
      sa.port = 1;
      if (connect(sock, reinterpret_cast<SOCKADDR*>(&sa), sizeof(sa)) == SOCKET_ERROR) {
        closesocket(sock);
        EmitEvent({
            {flutter::EncodableValue("event"), flutter::EncodableValue("error")},
            {flutter::EncodableValue("message"), flutter::EncodableValue("Bluetooth connect failed. Pair both devices first.")},
        });
        return;
      }
    }
    {
      std::lock_guard<std::mutex> lock(socket_mutex_);
      if (active_socket_ != INVALID_SOCKET) {
        shutdown(active_socket_, SD_BOTH);
        closesocket(active_socket_);
      }
      active_socket_ = sock;
      connected_address_ = address_str;
      connected_name_ = address_str;
    }
    EmitEvent({
        {flutter::EncodableValue("event"), flutter::EncodableValue("connection")},
        {flutter::EncodableValue("state"), flutter::EncodableValue("connected")},
        {flutter::EncodableValue("id"), flutter::EncodableValue(address_str)},
        {flutter::EncodableValue("name"), flutter::EncodableValue(address_str)},
    });
    ReadSocketLoop(sock, address_str, address_str);
  });
}

void WindowsBluetoothBridge::ReadSocketLoop(uintptr_t raw_sock, std::string peer_id,
                                            std::string peer_name) {
  SOCKET sock = static_cast<SOCKET>(raw_sock);
  while (!disposed_.load()) {
    uint8_t header[5]{};
    if (!RecvExact(sock, reinterpret_cast<char*>(header), sizeof(header))) break;
    uint8_t frame_type = header[0];
    uint32_t len = (static_cast<uint32_t>(header[1]) << 24) |
                   (static_cast<uint32_t>(header[2]) << 16) |
                   (static_cast<uint32_t>(header[3]) << 8) |
                   static_cast<uint32_t>(header[4]);
    if (len == 0 || len > kMaxFrameBytes) break;
    if (frame_type != kFrameJson && frame_type != kFramePcm && frame_type != kFramePlv1) {
      break;
    }
    std::string payload(len, '\0');
    if (!RecvExact(sock, payload.data(), len)) break;
    if (frame_type == kFrameJson) {
      std::string msg_type = ExtractJsonString(payload, "type");
      std::string text = ExtractJsonString(payload, "text");
      if (msg_type == "text" || msg_type == "file" || msg_type.empty()) {
        std::string file_name = ExtractJsonString(payload, "fileName");
        EmitEvent({
            {flutter::EncodableValue("event"), flutter::EncodableValue("payload")},
            {flutter::EncodableValue("id"), flutter::EncodableValue("bt_win_" + std::to_string(GetTickCount64()))},
            {flutter::EncodableValue("senderDeviceId"), flutter::EncodableValue(peer_id)},
            {flutter::EncodableValue("senderName"), flutter::EncodableValue(peer_name)},
            {flutter::EncodableValue("text"), flutter::EncodableValue(text)},
            {flutter::EncodableValue("fileName"), flutter::EncodableValue(file_name)},
            {flutter::EncodableValue("sizeBytes"), flutter::EncodableValue(static_cast<int>(text.size()))},
            {flutter::EncodableValue("timestamp"), flutter::EncodableValue(static_cast<int64_t>(GetTickCount64()))},
        });
        if (notification_cb_ && (!text.empty() || !file_name.empty())) {
          std::string body = msg_type == "file" ? ("Sent file: " + file_name) : text;
          std::string title = peer_name + " · Bluetooth";
          std::string conv = "bt:" + peer_id;
          {
            std::lock_guard<std::mutex> lock(ui_queue_mutex_);
            ui_queue_.push([this, title, body, conv]() {
              if (notification_cb_) notification_cb_(title, body, conv);
            });
          }
          if (post_ui_cb_) {
            post_ui_cb_();
          }
        }
      } else if (msg_type == "call_offer" || msg_type == "call_accept" ||
                 msg_type == "call_decline" || msg_type == "call_end") {
        EmitEvent({
            {flutter::EncodableValue("event"), flutter::EncodableValue("call_signal")},
            {flutter::EncodableValue("signal"), flutter::EncodableValue(msg_type)},
            {flutter::EncodableValue("senderDeviceId"), flutter::EncodableValue(peer_id)},
            {flutter::EncodableValue("senderName"), flutter::EncodableValue(peer_name)},
        });
      }
    } else if (frame_type == kFramePcm) {
      PlayIncomingPcm(payload.data(), payload.size());
    }
  }
  CloseActiveSocket(raw_sock);
}

void WindowsBluetoothBridge::StartVoiceLoop() {
  if (voice_running_.exchange(true)) return;
  {
    std::lock_guard<std::mutex> lock(socket_mutex_);
    if (active_socket_ == INVALID_SOCKET) {
      voice_running_.store(false);
      return;
    }
  }

  WAVEFORMATEX wfx{};
  wfx.wFormatTag = WAVE_FORMAT_PCM;
  wfx.nChannels = 1;
  wfx.nSamplesPerSec = kSampleRate;
  wfx.wBitsPerSample = 16;
  wfx.nBlockAlign = (wfx.nChannels * wfx.wBitsPerSample) / 8;
  wfx.nAvgBytesPerSec = wfx.nSamplesPerSec * wfx.nBlockAlign;

  // Open waveOut speaker device
  {
    std::lock_guard<std::mutex> lock(wave_out_mutex_);
    if (!wave_out_) {
      HWAVEOUT hwo = nullptr;
      if (waveOutOpen(&hwo, WAVE_MAPPER, &wfx, 0, 0, CALLBACK_NULL) == MMSYSERR_NOERROR) {
        wave_out_ = hwo;
      }
    }
  }

  // Dedicated capture thread: 20 ms chunks @ 16 kHz mono -> FRAME_PCM over RFCOMM
  TrackThread([this, wfx]() {
    HWAVEIN hwi = nullptr;
    if (waveInOpen(&hwi, WAVE_MAPPER, &wfx, 0, 0, CALLBACK_NULL) != MMSYSERR_NOERROR) {
      EmitEvent({
          {flutter::EncodableValue("event"), flutter::EncodableValue("error")},
          {flutter::EncodableValue("message"), flutter::EncodableValue("Windows microphone failed to initialize.")},
      });
      StopVoiceLoop();
      return;
    }

    constexpr int kNumBufs = 4;
    std::vector<std::vector<char>> buffers(kNumBufs, std::vector<char>(kPcmChunkBytes));
    std::vector<WAVEHDR> headers(kNumBufs);
    for (int i = 0; i < kNumBufs; ++i) {
      ZeroMemory(&headers[i], sizeof(WAVEHDR));
      headers[i].lpData = buffers[i].data();
      headers[i].dwBufferLength = static_cast<DWORD>(kPcmChunkBytes);
      waveInPrepareHeader(hwi, &headers[i], sizeof(WAVEHDR));
      waveInAddBuffer(hwi, &headers[i], sizeof(WAVEHDR));
    }
    waveInStart(hwi);

    int idx = 0;
    ULONGLONG last_level_ms = 0;
    while (voice_running_.load() && !disposed_.load()) {
      WAVEHDR& hdr = headers[idx];
      if ((hdr.dwFlags & WHDR_DONE) == 0) {
        Sleep(5);
        continue;
      }
      if (hdr.dwBytesRecorded > 0 && !muted_.load()) {
        std::string pcm(hdr.lpData, hdr.dwBytesRecorded);
        WriteFrame(kFramePcm, pcm);

        ULONGLONG now = GetTickCount64();
        if (now - last_level_ms >= 120) {
          last_level_ms = now;
          double sum = 0.0;
          size_t samples = hdr.dwBytesRecorded / 2;
          const auto* s16 = reinterpret_cast<const int16_t*>(hdr.lpData);
          for (size_t i = 0; i < samples; ++i) {
            double v = static_cast<double>(s16[i]) / 32768.0;
            sum += v * v;
          }
          double rms = samples > 0 ? std::min(1.0, std::sqrt(sum / samples) * 3.5) : 0.0;
          EmitEvent({
              {flutter::EncodableValue("event"), flutter::EncodableValue("audio_level")},
              {flutter::EncodableValue("level"), flutter::EncodableValue(rms)},
          });
        }
      }
      hdr.dwFlags &= ~WHDR_DONE;
      hdr.dwBytesRecorded = 0;
      waveInAddBuffer(hwi, &hdr, sizeof(WAVEHDR));
      idx = (idx + 1) % kNumBufs;
    }

    waveInStop(hwi);
    waveInReset(hwi);
    for (int i = 0; i < kNumBufs; ++i) {
      waveInUnprepareHeader(hwi, &headers[i], sizeof(WAVEHDR));
    }
    waveInClose(hwi);
  });
}

void WindowsBluetoothBridge::StopVoiceLoop() {
  voice_running_.store(false);
  std::unique_lock<std::mutex> lock(wave_out_mutex_);
  if (wave_out_) {
    HWAVEOUT hwo = static_cast<HWAVEOUT>(wave_out_);
    waveOutReset(hwo);
    wave_out_cv_.wait(lock, [this]() { return pending_wave_out_ == 0; });
    if (wave_out_ == hwo) {
      waveOutClose(hwo);
      wave_out_ = nullptr;
    }
  }
}

void WindowsBluetoothBridge::PlayIncomingPcm(const char* data, size_t len) {
  if (!voice_running_.load() || disposed_.load() || len == 0) return;
  auto* buf = new char[len];
  memcpy(buf, data, len);
  auto* hdr = new WAVEHDR{};
  hdr->lpData = buf;
  hdr->dwBufferLength = static_cast<DWORD>(len);
  HWAVEOUT hwo = nullptr;
  {
    std::lock_guard<std::mutex> lock(wave_out_mutex_);
    if (!wave_out_ || !voice_running_.load() || disposed_.load()) {
      delete hdr;
      delete[] buf;
      return;
    }
    hwo = static_cast<HWAVEOUT>(wave_out_);
    if (waveOutPrepareHeader(hwo, hdr, sizeof(WAVEHDR)) != MMSYSERR_NOERROR ||
        waveOutWrite(hwo, hdr, sizeof(WAVEHDR)) != MMSYSERR_NOERROR) {
      waveOutUnprepareHeader(hwo, hdr, sizeof(WAVEHDR));
      delete hdr;
      delete[] buf;
      return;
    }
    ++pending_wave_out_;
  }
  // Safe reclaim guarded by wave_out_mutex_ + pending_wave_out_ before waveOutClose().
  TrackThread([this, hwo, hdr, buf]() {
    int waits = 0;
    while (voice_running_.load() && !disposed_.load() &&
           (hdr->dwFlags & WHDR_DONE) == 0 && waits < 50) {
      Sleep(10);
      ++waits;
    }
    {
      std::lock_guard<std::mutex> lock(wave_out_mutex_);
      if (wave_out_ == hwo) {
        waveOutUnprepareHeader(hwo, hdr, sizeof(WAVEHDR));
      }
      if (pending_wave_out_ > 0) --pending_wave_out_;
      wave_out_cv_.notify_all();
    }
    delete hdr;
    delete[] buf;
  });
}

bool WindowsBluetoothBridge::WriteFrame(uint8_t frame_type, const std::string& payload) {
  std::lock_guard<std::mutex> lock(socket_mutex_);
  if (active_socket_ == INVALID_SOCKET || payload.size() > kMaxFrameBytes) return false;
  uint32_t len = static_cast<uint32_t>(payload.size());
  uint8_t header[5] = {
      frame_type,
      static_cast<uint8_t>((len >> 24) & 0xFF),
      static_cast<uint8_t>((len >> 16) & 0xFF),
      static_cast<uint8_t>((len >> 8) & 0xFF),
      static_cast<uint8_t>(len & 0xFF)};
  SOCKET sock = static_cast<SOCKET>(active_socket_);
  if (!SendAllBytes(sock, reinterpret_cast<const char*>(header), sizeof(header))) {
    return false;
  }
  return SendAllBytes(sock, payload.data(), payload.size());
}

void WindowsBluetoothBridge::CloseActiveSocket(uintptr_t expected_sock) {
  constexpr uintptr_t kAnySocket = static_cast<uintptr_t>(~0ULL);
  std::string prev_id;
  std::string prev_name;
  bool did_close = false;
  {
    std::lock_guard<std::mutex> lock(socket_mutex_);
    if (expected_sock != kAnySocket && active_socket_ != expected_sock) {
      return;
    }
    if (active_socket_ != INVALID_SOCKET) {
      shutdown(active_socket_, SD_BOTH);
      closesocket(active_socket_);
      active_socket_ = INVALID_SOCKET;
      did_close = true;
    }
    prev_id = std::move(connected_address_);
    prev_name = std::move(connected_name_);
  }
  if (did_close) {
    StopVoiceLoop();
  }
  if (!prev_id.empty()) {
    EmitEvent({
        {flutter::EncodableValue("event"), flutter::EncodableValue("connection")},
        {flutter::EncodableValue("state"), flutter::EncodableValue("disconnected")},
        {flutter::EncodableValue("id"), flutter::EncodableValue(prev_id)},
        {flutter::EncodableValue("name"), flutter::EncodableValue(prev_name)},
    });
  }
}

void WindowsBluetoothBridge::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const auto& method = call.method_name();
  if (method == "isAvailable") {
    result->Success(flutter::EncodableValue(IsRadioAvailable()));
  } else if (method == "isEnabled") {
    result->Success(flutter::EncodableValue(IsRadioEnabled()));
  } else if (method == "getLocalDeviceName") {
    result->Success(flutter::EncodableValue(ResolveLocalDeviceName()));
  } else if (method == "startServer") {
    StartRfcommServer();
    result->Success(flutter::EncodableValue(true));
  } else if (method == "startScan") {
    StartRfcommServer();
    TrackThread([this]() {
      auto devices = QueryBluetoothDevices(false);
      for (const auto& d : devices) {
        if (const auto* m = std::get_if<flutter::EncodableMap>(&d)) {
          flutter::EncodableMap evt = *m;
          evt[flutter::EncodableValue("event")] = flutter::EncodableValue("device");
          EmitEvent(evt);
        }
      }
    });
    result->Success(flutter::EncodableValue(true));
  } else if (method == "stopScan") {
    result->Success(flutter::EncodableValue(true));
  } else if (method == "getPairedDevices") {
    result->Success(flutter::EncodableValue(QueryBluetoothDevices(true)));
  } else if (method == "connect") {
    const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
    std::string address;
    if (args) {
      auto it = args->find(flutter::EncodableValue("address"));
      if (it != args->end()) {
        if (const auto* s = std::get_if<std::string>(&it->second)) address = *s;
      }
    }
    ConnectToDevice(address);
    result->Success(flutter::EncodableValue(true));
  } else if (method == "disconnect") {
    CloseActiveSocket();
    result->Success(flutter::EncodableValue(true));
  } else if (method == "sendPacket") {
    const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
    std::string type = "text";
    std::string text;
    std::string file_name;
    if (args) {
      auto get_str = [&](const char* k) -> std::string {
        auto it = args->find(flutter::EncodableValue(k));
        if (it != args->end()) {
          if (const auto* s = std::get_if<std::string>(&it->second)) return *s;
        }
        return {};
      };
      auto t = get_str("type");
      if (!t.empty()) type = t;
      text = get_str("text");
      file_name = get_str("fileName");
    }
    std::string json = "{\"type\":\"" + JsonEscape(type) + "\",\"text\":\"" +
                       JsonEscape(text) + "\"";
    if (!file_name.empty()) {
      json += ",\"fileName\":\"" + JsonEscape(file_name) + "\"";
    }
    json += ",\"sizeBytes\":" + std::to_string(text.size()) + "}";
    result->Success(flutter::EncodableValue(WriteFrame(kFrameJson, json)));
  } else if (method == "makeDiscoverable") {
    StartRfcommServer();
    bool enabled = false;
    BLUETOOTH_FIND_RADIO_PARAMS params{sizeof(BLUETOOTH_FIND_RADIO_PARAMS)};
    HANDLE radio = nullptr;
    HBLUETOOTH_RADIO_FIND h = BluetoothFindFirstRadio(&params, &radio);
    if (h) {
      enabled = BluetoothEnableDiscovery(radio, TRUE) != FALSE;
      CloseHandle(radio);
      BluetoothFindRadioClose(h);
    }
    if (!enabled) {
      ShellExecuteW(nullptr, L"open", L"ms-settings:bluetooth", nullptr,
                    nullptr, SW_SHOWNORMAL);
    }
    result->Success(flutter::EncodableValue(enabled || IsRadioEnabled()));
  } else if (method == "requestEnable") {
    const bool already_enabled = IsRadioEnabled();
    if (!already_enabled) {
      ShellExecuteW(nullptr, L"open", L"ms-settings:bluetooth", nullptr,
                    nullptr, SW_SHOWNORMAL);
    }
    result->Success(flutter::EncodableValue(already_enabled));
  } else if (method == "startVoiceStream") {
    StartVoiceLoop();
    result->Success(flutter::EncodableValue(voice_running_.load()));
  } else if (method == "stopVoiceStream") {
    StopVoiceLoop();
    result->Success(flutter::EncodableValue(true));
  } else if (method == "setMuted") {
    bool m = false;
    if (const auto* args = std::get_if<flutter::EncodableMap>(call.arguments())) {
      auto it = args->find(flutter::EncodableValue("muted"));
      if (it != args->end()) {
        if (const auto* b = std::get_if<bool>(&it->second)) m = *b;
      }
    }
    muted_.store(m);
    result->Success(flutter::EncodableValue(true));
  } else if (method == "setSpeaker" || method == "setSpeakerOn") {
    // Desktop Windows uses default system output device
    result->Success(flutter::EncodableValue(true));
  } else if (method == "getVoiceDiagnostics") {
    flutter::EncodableMap diag;
    diag[flutter::EncodableValue("isVoiceRunning")] = flutter::EncodableValue(voice_running_.load());
    diag[flutter::EncodableValue("encrypted")] = flutter::EncodableValue(false);
    diag[flutter::EncodableValue("activeTransport")] = flutter::EncodableValue("bt_rfcomm_winmm");
    result->Success(flutter::EncodableValue(diag));
  } else {
    result->NotImplemented();
  }
}
