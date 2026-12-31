#ifndef RUNNER_WINDOWS_NETWORK_ACCEL_H_
#define RUNNER_WINDOWS_NETWORK_ACCEL_H_

#include <flutter/encodable_value.h>

#include <cstdint>
#include <string>
#include <vector>

struct NetworkAdapterInfo {
  std::string name;
  std::string description;
  std::string ip;
  int64_t link_speed_mbps = 0;
  bool is_usb = false;
  bool is_wifi = false;
  bool is_recommended_fast_path = false;
};

// Enumerates active non-loopback IPv4 network adapters via GetAdaptersAddresses
// and classifies USB/RNDIS, Wi-Fi, link speed, and recommended fast path.
std::vector<NetworkAdapterInfo> EnumerateActiveNetworkAdapters();

// Converts enumerated adapters to a Flutter EncodableList of maps.
flutter::EncodableList GetNetworkAdaptersEncodable();

// Opens Windows Mobile Hotspot settings (ms-settings:network-mobilehotspot).
bool OpenMobileHotspotSettings();

// Queries accurate live Windows hardware radio states (Wi-Fi, LAN, USB,
// Mobile Hotspot, Bluetooth radio) and Windows privacy consent store values
// (camera, microphone, notifications) as a nested EncodableMap:
//   { "permissions": {...}, "hardware": {...} }.
flutter::EncodableMap GetWindowsHardwareStateEncodable();

// Opens an allowlisted Windows ms-settings: page by logical capability key
// ("wifi", "bluetooth", "hotspot", "camera", "microphone", "notifications",
// "firewall", "network", "storage").
bool OpenWindowsSettingsPage(const std::string& page);

#endif  // RUNNER_WINDOWS_NETWORK_ACCEL_H_
