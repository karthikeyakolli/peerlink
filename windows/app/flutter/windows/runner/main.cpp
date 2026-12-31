#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>
#include <shobjidl.h>

#include "flutter_window.h"
#include "utils.h"

namespace {

BOOL CALLBACK FindExistingPeerLinkWindow(HWND hwnd, LPARAM lparam) {
  wchar_t class_name[64]{};
  if (::GetClassNameW(hwnd, class_name, _countof(class_name)) == 0) {
    return TRUE;
  }
  if (::wcscmp(class_name, L"FLUTTER_RUNNER_WIN32_WINDOW") != 0) {
    return TRUE;
  }
  wchar_t title[256]{};
  if (::GetWindowTextW(hwnd, title, _countof(title)) > 0 &&
      ::wcsstr(title, L"PeerLink") != nullptr) {
    *reinterpret_cast<HWND*>(lparam) = hwnd;
    return FALSE;
  }
  return TRUE;
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  HANDLE single_instance_mutex = ::CreateMutexW(
      nullptr, FALSE, L"Local\\PeerLink.Desktop.SingleInstance.v1");
  if (single_instance_mutex != nullptr &&
      ::GetLastError() == ERROR_ALREADY_EXISTS) {
    HWND existing = ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", L"PeerLink");
    if (existing == nullptr) {
      ::EnumWindows(FindExistingPeerLinkWindow,
                    reinterpret_cast<LPARAM>(&existing));
    }
    if (existing != nullptr) {
      if (::IsIconic(existing)) {
        ::ShowWindow(existing, SW_RESTORE);
      } else {
        ::ShowWindow(existing, SW_SHOW);
      }
      ::SetForegroundWindow(existing);
    }
    ::CloseHandle(single_instance_mutex);
    return EXIT_SUCCESS;
  }

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  // Set explicit Win32 AppUserModelID for taskbar pinning and notification routing
  ::SetCurrentProcessExplicitAppUserModelID(L"PeerLink.Desktop.v1");

  FlutterWindow window(project);

  // Center window on primary monitor with responsive default dimensions
  const int screenWidth = ::GetSystemMetrics(SM_CXSCREEN);
  const int screenHeight = ::GetSystemMetrics(SM_CYSCREEN);
  const int windowWidth = 1280;
  const int windowHeight = 800;
  const int originX = (screenWidth > windowWidth) ? (screenWidth - windowWidth) / 2 : 40;
  const int originY = (screenHeight > windowHeight) ? (screenHeight - windowHeight) / 2 : 40;

  Win32Window::Point origin(originX, originY);
  Win32Window::Size size(windowWidth, windowHeight);
  if (!window.Create(L"PeerLink \u2014 Decentralized Personal Data Network", origin, size)) {
    if (single_instance_mutex != nullptr) {
      ::CloseHandle(single_instance_mutex);
    }
    ::CoUninitialize();
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  if (single_instance_mutex != nullptr) {
    ::CloseHandle(single_instance_mutex);
  }
  return EXIT_SUCCESS;
}
