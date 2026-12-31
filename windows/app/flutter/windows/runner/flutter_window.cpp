#include "flutter_window.h"

#include <flutter/standard_method_codec.h>
#include <optional>
#include <string>
#include <vector>

#include "flutter/generated_plugin_registrant.h"
#include "resource.h"
#include "windows_network_accel.h"

namespace {
constexpr UINT kTrayIconCallbackMessage = WM_APP + 101;
constexpr UINT kBtUiDispatchMessage = WM_APP + 102;
constexpr UINT kTrayIconId = 1001;
constexpr UINT_PTR kTrayMenuOpen = 2001;
constexpr UINT_PTR kTrayMenuQuickSend = 2002;
constexpr UINT_PTR kTrayMenuExit = 2003;
constexpr int kQuickSendHotkeyId = 3001;
constexpr wchar_t kRunKeyPath[] = L"Software\\Microsoft\\Windows\\CurrentVersion\\Run";
constexpr wchar_t kRunValueName[] = L"PeerLink";
constexpr wchar_t kContextMenuKeyPath[] = L"Software\\Classes\\*\\shell\\PeerLinkSend";
constexpr wchar_t kContextMenuCmdPath[] = L"Software\\Classes\\*\\shell\\PeerLinkSend\\command";

std::string WideToUtf8(const std::wstring& wide) {
  if (wide.empty()) return {};
  int size_needed = WideCharToMultiByte(
      CP_UTF8, 0, wide.c_str(), static_cast<int>(wide.size()), nullptr, 0,
      nullptr, nullptr);
  if (size_needed <= 0) return {};
  std::string result(size_needed, '\0');
  WideCharToMultiByte(CP_UTF8, 0, wide.c_str(), static_cast<int>(wide.size()),
                      result.data(), size_needed, nullptr, nullptr);
  return result;
}

std::wstring Utf8ToWide(const std::string& utf8) {
  if (utf8.empty()) return {};
  int size_needed = MultiByteToWideChar(
      CP_UTF8, 0, utf8.c_str(), static_cast<int>(utf8.size()), nullptr, 0);
  if (size_needed <= 0) return {};
  std::wstring result(size_needed, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(), static_cast<int>(utf8.size()),
                      result.data(), size_needed);
  return result;
}
}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  // Set up MethodChannel for native Explorer drag-and-drop & System Tray Quick-Send
  desktop_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "org.peerlink/desktop_shell",
          &flutter::StandardMethodCodec::GetInstance());
  desktop_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
        const auto& method = call.method_name();
        if (method == "openWithNativeApp") {
          const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
          std::string path;
          if (args) {
            auto it = args->find(flutter::EncodableValue("path"));
            if (it != args->end()) {
              if (const auto* s = std::get_if<std::string>(&it->second)) path = *s;
            }
          }
          if (path.empty()) {
            result->Success(flutter::EncodableValue(false));
            return;
          }
          std::wstring wide = Utf8ToWide(path);
          auto lower = wide;
          for (auto& ch : lower) ch = static_cast<wchar_t>(towlower(ch));
          bool is_http_url =
              lower.rfind(L"http://", 0) == 0 || lower.rfind(L"https://", 0) == 0;
          if (!is_http_url) {
            // Rule 10: Never auto-execute dangerous received file types.
            DWORD attrs = GetFileAttributesW(wide.c_str());
            if (attrs == INVALID_FILE_ATTRIBUTES ||
                (attrs & FILE_ATTRIBUTE_REPARSE_POINT) != 0) {
              result->Success(flutter::EncodableValue(false));
              return;
            }
            // Trim trailing spaces and dots (Windows strips them when resolving).
            while (!lower.empty() &&
                   (lower.back() == L' ' || lower.back() == L'.')) {
              lower.pop_back();
            }
            static const wchar_t* const kBlockedExts[] = {
                L".exe", L".bat", L".cmd", L".ps1", L".psm1", L".psd1", L".vbs",
                L".vbe", L".vb", L".js", L".jse", L".wsf", L".wsh", L".ws",
                L".msi", L".msp", L".hta", L".scr", L".pif", L".com", L".lnk",
                L".url", L".website", L".reg", L".dll", L".py", L".pyw", L".jar",
                L".cpl", L".msc", L".scf", L".sct", L".application",
                L".appref-ms", L".gadget", L".inf", L".chm", L".xll", L".mht",
                L".mhtml", L".svg", L".iso", L".img", L".vhd", L".vhdx"};
            for (const wchar_t* ext : kBlockedExts) {
              size_t ext_len = wcslen(ext);
              if (lower.size() >= ext_len &&
                  lower.compare(lower.size() - ext_len, ext_len, ext) == 0) {
                result->Success(flutter::EncodableValue(false));
                return;
              }
            }
          }
          HINSTANCE h = ShellExecuteW(nullptr, L"open", wide.c_str(), nullptr, nullptr, SW_SHOWNORMAL);
          result->Success(flutter::EncodableValue(reinterpret_cast<INT_PTR>(h) > 32));
        } else if (method == "isRunAtStartupEnabled") {
          result->Success(flutter::EncodableValue(IsRunAtStartupEnabled()));
        } else if (method == "setRunAtStartupEnabled") {
          bool enable = false;
          if (const auto* args = std::get_if<flutter::EncodableMap>(call.arguments())) {
            auto it = args->find(flutter::EncodableValue("enabled"));
            if (it != args->end()) {
              if (const auto* b = std::get_if<bool>(&it->second)) enable = *b;
            }
          }
          result->Success(flutter::EncodableValue(SetRunAtStartupEnabled(enable)));
        } else if (method == "isExplorerContextMenuEnabled") {
          result->Success(flutter::EncodableValue(IsExplorerContextMenuEnabled()));
        } else if (method == "setExplorerContextMenuEnabled") {
          bool enable = false;
          if (const auto* args = std::get_if<flutter::EncodableMap>(call.arguments())) {
            auto it = args->find(flutter::EncodableValue("enabled"));
            if (it != args->end()) {
              if (const auto* b = std::get_if<bool>(&it->second)) enable = *b;
            }
          }
          result->Success(flutter::EncodableValue(SetExplorerContextMenuEnabled(enable)));
        } else if (method == "openFirewallSettings") {
          HINSTANCE h = ShellExecuteW(
              nullptr, L"open", L"ms-settings:network-status", nullptr, nullptr, SW_SHOWNORMAL);
          result->Success(flutter::EncodableValue(reinterpret_cast<INT_PTR>(h) > 32));
        } else if (method == "runFirewallHelper") {
          const wchar_t* kHelperName = L"Allow LAN & HyperBeam Firewall.cmd";
          std::wstring exe_path = GetExecutablePath();
          std::wstring exe_dir;
          size_t sep = exe_path.find_last_of(L"\\/");
          if (sep != std::wstring::npos) {
            exe_dir = exe_path.substr(0, sep);
          }
          std::vector<std::wstring> candidates;
          if (!exe_dir.empty()) {
            candidates.push_back(exe_dir + L"\\" + kHelperName);
            size_t parent_sep = exe_dir.find_last_of(L"\\/");
            if (parent_sep != std::wstring::npos) {
              candidates.push_back(
                  exe_dir.substr(0, parent_sep) +
                  L"\\dist_share\\PeerLink-Windows-x64\\" + kHelperName);
            }
          }
          std::wstring cmd_path;
          for (const auto& candidate : candidates) {
            DWORD attrs = GetFileAttributesW(candidate.c_str());
            if (attrs != INVALID_FILE_ATTRIBUTES &&
                (attrs & FILE_ATTRIBUTE_DIRECTORY) == 0 &&
                (attrs & FILE_ATTRIBUTE_REPARSE_POINT) == 0) {
              cmd_path = candidate;
              break;
            }
          }
          if (cmd_path.empty()) {
            result->Success(flutter::EncodableValue(false));
            return;
          }
          HINSTANCE h = ShellExecuteW(
              nullptr, L"runas", cmd_path.c_str(), nullptr, nullptr, SW_SHOWNORMAL);
          result->Success(flutter::EncodableValue(reinterpret_cast<INT_PTR>(h) > 32));
        } else if (method == "getNetworkAdapters") {
          result->Success(flutter::EncodableValue(GetNetworkAdaptersEncodable()));
        } else if (method == "openMobileHotspotSettings") {
          result->Success(flutter::EncodableValue(OpenMobileHotspotSettings()));
        } else if (method == "getHardwareState") {
          result->Success(flutter::EncodableValue(GetWindowsHardwareStateEncodable()));
        } else if (method == "openSettingsPage") {
          std::string page;
          if (const auto* args = std::get_if<flutter::EncodableMap>(call.arguments())) {
            auto it = args->find(flutter::EncodableValue("page"));
            if (it != args->end()) {
              if (const auto* s = std::get_if<std::string>(&it->second)) page = *s;
            }
          }
          result->Success(flutter::EncodableValue(OpenWindowsSettingsPage(page)));
        } else if (method == "startScreenCast") {
          if (!screen_cast_server_) {
            screen_cast_server_ = std::make_unique<WindowsScreenCastServer>();
          }
          int port = 8790;
          if (const auto* args = std::get_if<flutter::EncodableMap>(call.arguments())) {
            auto it = args->find(flutter::EncodableValue("port"));
            if (it != args->end()) {
              if (const auto* p = std::get_if<int32_t>(&it->second)) {
                if (*p >= 1024 && *p <= 65535) port = *p;
              } else if (const auto* p64 = std::get_if<int64_t>(&it->second)) {
                if (*p64 >= 1024 && *p64 <= 65535) port = static_cast<int>(*p64);
              }
            }
          }
          const bool started = screen_cast_server_->Start(port);
          flutter::EncodableMap status = screen_cast_server_->GetStatusEncodable();
          if (!started) {
            status[flutter::EncodableValue("running")] = flutter::EncodableValue(false);
            auto err_it = status.find(flutter::EncodableValue("lastError"));
            if (err_it == status.end()) {
              status[flutter::EncodableValue("lastError")] =
                  flutter::EncodableValue("Failed to start screen cast server");
            } else if (const auto* s = std::get_if<std::string>(&err_it->second);
                       !s || s->empty()) {
              status[flutter::EncodableValue("lastError")] =
                  flutter::EncodableValue("Failed to start screen cast server");
            }
          }
          result->Success(flutter::EncodableValue(status));
        } else if (method == "stopScreenCast") {
          if (screen_cast_server_) {
            screen_cast_server_->Stop();
          }
          result->Success(flutter::EncodableValue(true));
        } else if (method == "getScreenCastStatus") {
          if (!screen_cast_server_) {
            flutter::EncodableMap off;
            off[flutter::EncodableValue("running")] = flutter::EncodableValue(false);
            off[flutter::EncodableValue("port")] = flutter::EncodableValue(8790);
            off[flutter::EncodableValue("url")] = flutter::EncodableValue("");
            off[flutter::EncodableValue("activeViewers")] = flutter::EncodableValue(0);
            off[flutter::EncodableValue("framesSent")] = flutter::EncodableValue(int64_t{0});
            off[flutter::EncodableValue("lastError")] = flutter::EncodableValue("");
            result->Success(flutter::EncodableValue(off));
          } else {
            result->Success(flutter::EncodableValue(screen_cast_server_->GetStatusEncodable()));
          }
        } else {
          result->NotImplemented();
        }
      });

  // Set up MethodChannel for Windows toast/balloon notifications & deep-link parity
  chat_deeplink_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "org.peerlink/chat_deeplink",
          &flutter::StandardMethodCodec::GetInstance());
  chat_deeplink_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
        const auto& method = call.method_name();
        if (method == "consumePendingConversation") {
          if (pending_conversation_id_.empty()) {
            result->Success(flutter::EncodableValue());
          } else {
            std::string id = pending_conversation_id_;
            pending_conversation_id_.clear();
            result->Success(flutter::EncodableValue(id));
          }
        } else if (method == "isIgnoringBatteryOptimizations" ||
                   method == "requestIgnoreBatteryOptimizations") {
          result->Success(flutter::EncodableValue(true));
        } else if (method == "showNotification") {
          const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
          std::string title = "PeerLink";
          std::string body;
          std::string conv_id;
          if (args) {
            auto it_t = args->find(flutter::EncodableValue("title"));
            if (it_t != args->end()) {
              if (const auto* s = std::get_if<std::string>(&it_t->second)) title = *s;
            }
            auto it_b = args->find(flutter::EncodableValue("body"));
            if (it_b != args->end()) {
              if (const auto* s = std::get_if<std::string>(&it_b->second)) body = *s;
            }
            auto it_c = args->find(flutter::EncodableValue("conversationId"));
            if (it_c != args->end()) {
              if (const auto* s = std::get_if<std::string>(&it_c->second)) conv_id = *s;
            }
          }
          ShowToastNotification(GetHandle(), Utf8ToWide(title), Utf8ToWide(body), conv_id);
          result->Success(flutter::EncodableValue(true));
        } else {
          result->NotImplemented();
        }
      });

  // Enable Windows Explorer drag-and-drop directly onto the PeerLink window
  DragAcceptFiles(GetHandle(), TRUE);

  // Register minimalist Windows System Tray icon for Quick-Send
  SetupTrayIcon(GetHandle());

  // Register global hotkey Ctrl+Shift+S for Quick-Send
  hotkey_registered_ = RegisterHotKey(
      GetHandle(), kQuickSendHotkeyId,
      MOD_CONTROL | MOD_SHIFT | MOD_NOREPEAT, 'S') == TRUE;

  // Initialize native Win32 Bluetooth Classic (RFCOMM) bridge
  bluetooth_bridge_ = std::make_unique<WindowsBluetoothBridge>(
      flutter_controller_->engine()->messenger());
  HWND win_handle = GetHandle();
  bluetooth_bridge_->SetUiPostCallback([win_handle]() {
    PostMessageW(win_handle, kBtUiDispatchMessage, 0, 0);
  });
  bluetooth_bridge_->SetNotificationCallback(
      [this](const std::string& title, const std::string& body,
             const std::string& conversation_id) {
        ShowToastNotification(GetHandle(), Utf8ToWide(title), Utf8ToWide(body),
                              conversation_id);
      });

  // Initialize honest Win32 BLE Mesh runtime status bridge (org.peerlink/mesh)
  mesh_bridge_ = std::make_unique<WindowsMeshBridge>(
      flutter_controller_->engine()->messenger());

  // Initialize native Win32/Winsock2 PLHB/1 HyperBeam transfer engine
  hyperbeam_engine_ = std::make_unique<WindowsHyperBeamEngine>();
  hyperbeam_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "org.peerlink/hyperbeam",
          &flutter::StandardMethodCodec::GetInstance());
  hyperbeam_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
        const auto& method = call.method_name();
        if (method == "getStatus") {
          const HyperBeamStatus st = hyperbeam_engine_->GetStatus();
          flutter::EncodableMap map;
          map[flutter::EncodableValue("running")] = flutter::EncodableValue(st.running);
          map[flutter::EncodableValue("port")] = flutter::EncodableValue(st.port);
          map[flutter::EncodableValue("saveDir")] = flutter::EncodableValue(st.save_dir);
          map[flutter::EncodableValue("activeTransfers")] = flutter::EncodableValue(st.active_transfers);
          map[flutter::EncodableValue("bytesSent")] =
              flutter::EncodableValue(static_cast<int64_t>(st.bytes_sent));
          map[flutter::EncodableValue("bytesReceived")] =
              flutter::EncodableValue(static_cast<int64_t>(st.bytes_received));
          map[flutter::EncodableValue("encryptedCapable")] =
              flutter::EncodableValue(st.encrypted_capable);
          map[flutter::EncodableValue("cryptoSelfTestOk")] =
              flutter::EncodableValue(st.crypto_self_test_ok);
          map[flutter::EncodableValue("lastError")] = flutter::EncodableValue(st.last_error);
          result->Success(flutter::EncodableValue(map));
        } else if (method == "startServer") {
          int port = WindowsHyperBeamEngine::kDefaultPort;
          std::string save_dir;
          if (const auto* args = std::get_if<flutter::EncodableMap>(call.arguments())) {
            auto it_p = args->find(flutter::EncodableValue("port"));
            if (it_p != args->end()) {
              if (const auto* v = std::get_if<int32_t>(&it_p->second)) {
                if (*v < 1 || *v > 65535) {
                  result->Success(flutter::EncodableValue(false));
                  return;
                }
                port = *v;
              } else if (const auto* v64 = std::get_if<int64_t>(&it_p->second)) {
                if (*v64 < 1 || *v64 > 65535) {
                  result->Success(flutter::EncodableValue(false));
                  return;
                }
                port = static_cast<int>(*v64);
              }
            }
            auto it_d = args->find(flutter::EncodableValue("saveDir"));
            if (it_d != args->end()) {
              if (const auto* s = std::get_if<std::string>(&it_d->second)) save_dir = *s;
            }
          }
          result->Success(flutter::EncodableValue(hyperbeam_engine_->StartServer(port, save_dir)));
        } else if (method == "stopServer") {
          hyperbeam_engine_->StopServer();
          result->Success(flutter::EncodableValue(true));
        } else if (method == "sendFile") {
          std::string host;
          int port = WindowsHyperBeamEngine::kDefaultPort;
          std::string file_path;
          if (const auto* args = std::get_if<flutter::EncodableMap>(call.arguments())) {
            auto it_h = args->find(flutter::EncodableValue("host"));
            if (it_h != args->end()) {
              if (const auto* s = std::get_if<std::string>(&it_h->second)) host = *s;
            }
            auto it_p = args->find(flutter::EncodableValue("port"));
            if (it_p != args->end()) {
              if (const auto* v = std::get_if<int32_t>(&it_p->second)) {
                if (*v < 1 || *v > 65535) {
                  result->Success(flutter::EncodableValue(false));
                  return;
                }
                port = *v;
              } else if (const auto* v64 = std::get_if<int64_t>(&it_p->second)) {
                if (*v64 < 1 || *v64 > 65535) {
                  result->Success(flutter::EncodableValue(false));
                  return;
                }
                port = static_cast<int>(*v64);
              }
            }
            auto it_f = args->find(flutter::EncodableValue("filePath"));
            if (it_f != args->end()) {
              if (const auto* s = std::get_if<std::string>(&it_f->second)) file_path = *s;
            }
          }
          result->Success(flutter::EncodableValue(hyperbeam_engine_->SendFile(host, port, file_path)));
        } else {
          result->NotImplemented();
        }
      });

  // Initialize native Win32/Winsock2 RFC 6762 mDNS advertiser on port 8765.
  mdns_advertiser_ = std::make_unique<WindowsMdnsAdvertiser>();
  mdns_advertiser_->Start(WindowsMdnsAdvertiser::kDefaultPort);

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  if (screen_cast_server_) {
    screen_cast_server_->Stop();
    screen_cast_server_.reset();
  }
  if (hotkey_registered_) {
    UnregisterHotKey(GetHandle(), kQuickSendHotkeyId);
    hotkey_registered_ = false;
  }
  RemoveTrayIcon();
  if (mdns_advertiser_) {
    mdns_advertiser_->Stop();
    mdns_advertiser_ = nullptr;
  }
  if (hyperbeam_channel_) {
    hyperbeam_channel_->SetMethodCallHandler(nullptr);
    hyperbeam_channel_ = nullptr;
  }
  if (hyperbeam_engine_) {
    hyperbeam_engine_->Dispose();
    hyperbeam_engine_ = nullptr;
  }
  if (mesh_bridge_) {
    mesh_bridge_->Dispose();
    mesh_bridge_ = nullptr;
  }
  if (bluetooth_bridge_) {
    bluetooth_bridge_->Dispose();
    bluetooth_bridge_ = nullptr;
  }
  if (chat_deeplink_channel_) {
    chat_deeplink_channel_->SetMethodCallHandler(nullptr);
    chat_deeplink_channel_ = nullptr;
  }
  if (desktop_channel_) {
    desktop_channel_->SetMethodCallHandler(nullptr);
    desktop_channel_ = nullptr;
  }
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

void FlutterWindow::SetupTrayIcon(HWND hwnd) {
  ZeroMemory(&tray_icon_data_, sizeof(tray_icon_data_));
  tray_icon_data_.cbSize = sizeof(NOTIFYICONDATAW);
  tray_icon_data_.hWnd = hwnd;
  tray_icon_data_.uID = kTrayIconId;
  tray_icon_data_.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP;
  tray_icon_data_.uCallbackMessage = kTrayIconCallbackMessage;
  tray_icon_data_.hIcon = LoadIcon(GetModuleHandle(nullptr), MAKEINTRESOURCE(IDI_APP_ICON));
  if (!tray_icon_data_.hIcon) {
    tray_icon_data_.hIcon = LoadIcon(nullptr, IDI_APPLICATION);
  }
  wcsncpy_s(tray_icon_data_.szTip, L"PeerLink — Drop files or right-click to Quick-Send", _TRUNCATE);
  tray_icon_added_ = Shell_NotifyIconW(NIM_ADD, &tray_icon_data_) == TRUE;
}

void FlutterWindow::RemoveTrayIcon() {
  if (tray_icon_added_) {
    Shell_NotifyIconW(NIM_DELETE, &tray_icon_data_);
    tray_icon_added_ = false;
  }
}

void FlutterWindow::ShowToastNotification(HWND hwnd,
                                          const std::wstring& title,
                                          const std::wstring& body,
                                          const std::string& conversation_id) {
  if (!tray_icon_added_) return;
  last_toast_conversation_id_ = conversation_id;
  NOTIFYICONDATAW nid = tray_icon_data_;
  nid.uFlags = NIF_INFO;
  nid.dwInfoFlags = NIIF_INFO;
  wcsncpy_s(nid.szInfoTitle, title.c_str(), _TRUNCATE);
  wcsncpy_s(nid.szInfo, body.c_str(), _TRUNCATE);
  Shell_NotifyIconW(NIM_MODIFY, &nid);
  (void)hwnd;
}

void FlutterWindow::RestoreAndFocusWindow(HWND hwnd) {
  if (IsIconic(hwnd)) {
    ShowWindow(hwnd, SW_RESTORE);
  } else {
    ShowWindow(hwnd, SW_SHOW);
  }
  SetForegroundWindow(hwnd);
}

void FlutterWindow::ShowTrayContextMenu(HWND hwnd) {
  POINT pt;
  GetCursorPos(&pt);
  HMENU menu = CreatePopupMenu();
  if (!menu) return;

  AppendMenuW(menu, MF_STRING, kTrayMenuOpen, L"Open PeerLink");
  AppendMenuW(menu, MF_STRING, kTrayMenuQuickSend, L"Quick-Send Files...");
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  AppendMenuW(menu, MF_STRING, kTrayMenuExit, L"Exit PeerLink");

  SetForegroundWindow(hwnd);
  UINT cmd = TrackPopupMenu(menu, TPM_RETURNCMD | TPM_NONOTIFY | TPM_RIGHTBUTTON,
                            pt.x, pt.y, 0, hwnd, nullptr);
  DestroyMenu(menu);

  if (cmd == kTrayMenuOpen) {
    RestoreAndFocusWindow(hwnd);
  } else if (cmd == kTrayMenuQuickSend) {
    RestoreAndFocusWindow(hwnd);
    if (desktop_channel_) {
      desktop_channel_->InvokeMethod("onTrayQuickSend", nullptr);
    }
  } else if (cmd == kTrayMenuExit) {
    force_exit_ = true;
    RemoveTrayIcon();
    PostQuitMessage(0);
  }
}

std::wstring FlutterWindow::GetExecutablePath() {
  wchar_t buf[MAX_PATH]{};
  DWORD len = GetModuleFileNameW(nullptr, buf, MAX_PATH);
  return std::wstring(buf, len);
}

bool FlutterWindow::IsRunAtStartupEnabled() {
  HKEY hkey = nullptr;
  if (RegOpenKeyExW(HKEY_CURRENT_USER, kRunKeyPath, 0, KEY_READ, &hkey) != ERROR_SUCCESS) {
    return false;
  }
  DWORD type = 0;
  DWORD size = 0;
  LONG rc = RegQueryValueExW(hkey, kRunValueName, nullptr, &type, nullptr, &size);
  RegCloseKey(hkey);
  return rc == ERROR_SUCCESS && type == REG_SZ && size > 0;
}

bool FlutterWindow::SetRunAtStartupEnabled(bool enable) {
  HKEY hkey = nullptr;
  if (RegCreateKeyExW(HKEY_CURRENT_USER, kRunKeyPath, 0, nullptr, 0,
                      KEY_SET_VALUE, nullptr, &hkey, nullptr) != ERROR_SUCCESS) {
    return false;
  }
  LONG rc = ERROR_SUCCESS;
  if (enable) {
    std::wstring val = L"\"" + GetExecutablePath() + L"\"";
    rc = RegSetValueExW(
        hkey, kRunValueName, 0, REG_SZ,
        reinterpret_cast<const BYTE*>(val.c_str()),
        static_cast<DWORD>((val.size() + 1) * sizeof(wchar_t)));
  } else {
    rc = RegDeleteValueW(hkey, kRunValueName);
    if (rc == ERROR_FILE_NOT_FOUND) rc = ERROR_SUCCESS;
  }
  RegCloseKey(hkey);
  return rc == ERROR_SUCCESS;
}

bool FlutterWindow::IsExplorerContextMenuEnabled() {
  HKEY hkey = nullptr;
  if (RegOpenKeyExW(HKEY_CURRENT_USER, kContextMenuKeyPath, 0, KEY_READ, &hkey) != ERROR_SUCCESS) {
    return false;
  }
  RegCloseKey(hkey);
  return true;
}

bool FlutterWindow::SetExplorerContextMenuEnabled(bool enable) {
  if (!enable) {
    RegDeleteKeyW(HKEY_CURRENT_USER, kContextMenuCmdPath);
    LONG rc = RegDeleteKeyW(HKEY_CURRENT_USER, kContextMenuKeyPath);
    return rc == ERROR_SUCCESS || rc == ERROR_FILE_NOT_FOUND;
  }
  HKEY hkey = nullptr;
  if (RegCreateKeyExW(HKEY_CURRENT_USER, kContextMenuKeyPath, 0, nullptr, 0,
                      KEY_SET_VALUE, nullptr, &hkey, nullptr) != ERROR_SUCCESS) {
    return false;
  }
  const wchar_t* label = L"Send with PeerLink";
  RegSetValueExW(hkey, nullptr, 0, REG_SZ,
                 reinterpret_cast<const BYTE*>(label),
                 static_cast<DWORD>((wcslen(label) + 1) * sizeof(wchar_t)));
  std::wstring icon = GetExecutablePath() + L",0";
  RegSetValueExW(hkey, L"Icon", 0, REG_SZ,
                 reinterpret_cast<const BYTE*>(icon.c_str()),
                 static_cast<DWORD>((icon.size() + 1) * sizeof(wchar_t)));
  RegCloseKey(hkey);

  if (RegCreateKeyExW(HKEY_CURRENT_USER, kContextMenuCmdPath, 0, nullptr, 0,
                      KEY_SET_VALUE, nullptr, &hkey, nullptr) != ERROR_SUCCESS) {
    return false;
  }
  std::wstring cmd = L"\"" + GetExecutablePath() + L"\" \"%1\"";
  LONG rc = RegSetValueExW(hkey, nullptr, 0, REG_SZ,
                           reinterpret_cast<const BYTE*>(cmd.c_str()),
                           static_cast<DWORD>((cmd.size() + 1) * sizeof(wchar_t)));
  RegCloseKey(hkey);
  return rc == ERROR_SUCCESS;
}

void FlutterWindow::HandleDroppedFiles(HWND hwnd, HDROP hdrop) {
  UINT count = DragQueryFileW(hdrop, 0xFFFFFFFF, nullptr, 0);
  flutter::EncodableList dropped_paths;
  for (UINT i = 0; i < count; ++i) {
    UINT len = DragQueryFileW(hdrop, i, nullptr, 0);
    if (len == 0) continue;
    std::wstring path_buf(len + 1, L'\0');
    DragQueryFileW(hdrop, i, path_buf.data(), len + 1);
    path_buf.resize(len);
    std::string utf8 = WideToUtf8(path_buf);
    if (!utf8.empty()) {
      dropped_paths.push_back(flutter::EncodableValue(utf8));
    }
  }
  DragFinish(hdrop);

  if (!dropped_paths.empty()) {
    RestoreAndFocusWindow(hwnd);
    if (desktop_channel_) {
      desktop_channel_->InvokeMethod(
          "onFilesDropped",
          std::make_unique<flutter::EncodableValue>(dropped_paths));
    }
  }
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      if (flutter_controller_ && flutter_controller_->engine()) {
        flutter_controller_->engine()->ReloadSystemFonts();
      }
      break;
    case WM_DROPFILES:
      HandleDroppedFiles(hwnd, reinterpret_cast<HDROP>(wparam));
      return 0;
    case WM_HOTKEY:
      if (wparam == kQuickSendHotkeyId) {
        RestoreAndFocusWindow(hwnd);
        if (desktop_channel_) {
          desktop_channel_->InvokeMethod("onTrayQuickSend", nullptr);
        }
        return 0;
      }
      break;
    case WM_CLOSE:
      if (tray_icon_added_ && !force_exit_) {
        ShowWindow(hwnd, SW_HIDE);
        return 0;
      }
      break;
    case kBtUiDispatchMessage:
      if (bluetooth_bridge_) {
        bluetooth_bridge_->DrainPendingUiTasks();
      }
      return 0;
    case kTrayIconCallbackMessage:
      if (lparam == WM_LBUTTONUP || lparam == WM_LBUTTONDBLCLK) {
        RestoreAndFocusWindow(hwnd);
      } else if (lparam == NIN_BALLOONUSERCLICK) {
        RestoreAndFocusWindow(hwnd);
        if (!last_toast_conversation_id_.empty() && chat_deeplink_channel_) {
          pending_conversation_id_ = last_toast_conversation_id_;
          flutter::EncodableMap payload;
          payload[flutter::EncodableValue("conversationId")] =
              flutter::EncodableValue(last_toast_conversation_id_);
          chat_deeplink_channel_->InvokeMethod(
              "openConversation",
              std::make_unique<flutter::EncodableValue>(payload));
        }
      } else if (lparam == WM_RBUTTONUP || lparam == WM_CONTEXTMENU) {
        ShowTrayContextMenu(hwnd);
      }
      return 0;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
