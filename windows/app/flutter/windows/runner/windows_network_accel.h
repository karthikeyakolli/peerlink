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

#endif  // RUNNER_WINDOWS_NETWORK_ACCEL_H_
