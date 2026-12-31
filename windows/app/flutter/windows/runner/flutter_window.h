#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>
#include <shellapi.h>

#include <memory>

#include "win32_window.h"
#include "windows_bluetooth_bridge.h"
#include "windows_hyperbeam_engine.h"
#include "windows_mdns_advertiser.h"
#include "windows_mesh_bridge.h"
#include "windows_screen_cast.h"

// A window that hosts the Flutter view with native Windows Explorer drag-and-drop
// (WM_DROPFILES) and System Tray Quick-Send support.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  void SetupTrayIcon(HWND hwnd);
  void RemoveTrayIcon();
  void ShowTrayContextMenu(HWND hwnd);
  void ShowToastNotification(HWND hwnd, const std::wstring& title,
                             const std::wstring& body,
                             const std::string& conversation_id);
  void RestoreAndFocusWindow(HWND hwnd);
  void HandleDroppedFiles(HWND hwnd, HDROP hdrop);

  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // MethodChannel for native desktop drag-and-drop and system tray Quick-Send.
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> desktop_channel_;

  // MethodChannel for Windows toast/balloon notifications & deep-link parity.
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> chat_deeplink_channel_;
  std::string pending_conversation_id_;
  std::string last_toast_conversation_id_;

  // Native Win32/Winsock Bluetooth Classic (RFCOMM) bridge.
  std::unique_ptr<WindowsBluetoothBridge> bluetooth_bridge_;

  // Honest Win32 BLE Mesh runtime status contract bridge (org.peerlink/mesh).
  std::unique_ptr<WindowsMeshBridge> mesh_bridge_;

  // Native Win32/Winsock2 PLHB/1 HyperBeam transfer engine (org.peerlink/hyperbeam).
  std::unique_ptr<WindowsHyperBeamEngine> hyperbeam_engine_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> hyperbeam_channel_;

  // Native Win32/Winsock2 RFC 6762 mDNS advertiser (_peerlink._tcp.local.).
  std::unique_ptr<WindowsMdnsAdvertiser> mdns_advertiser_;

  // Native Win32 GDI+ token-protected LAN MJPEG Screen Cast server.
  std::unique_ptr<WindowsScreenCastServer> screen_cast_server_;

  bool IsRunAtStartupEnabled();
  bool SetRunAtStartupEnabled(bool enable);
  bool IsExplorerContextMenuEnabled();
  bool SetExplorerContextMenuEnabled(bool enable);
  std::wstring GetExecutablePath();

  // Windows system tray icon metadata.
  NOTIFYICONDATAW tray_icon_data_{};
  bool tray_icon_added_ = false;
  bool force_exit_ = false;
  bool hotkey_registered_ = false;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
