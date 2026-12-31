#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <winsock2.h>
#include <ws2tcpip.h>
#include <iphlpapi.h>
#include <bluetoothapis.h>
#include <netlistmgr.h>
#include <objbase.h>
#include <shellapi.h>
#include <winreg.h>

#pragma comment(lib, "bthprops.lib")

#include "windows_network_accel.h"

#include <algorithm>
#include <cctype>
#include <cstdio>
#include <cwctype>
#include <limits>
#include <string>
#include <vector>

namespace {

std::string WideToUtf8(const wchar_t* wide) {
  if (!wide || wide[0] == L'\0') return {};
  int size_needed = WideCharToMultiByte(CP_UTF8, 0, wide, -1, nullptr, 0,
                                        nullptr, nullptr);
  if (size_needed <= 1) return {};
  std::string result(size_needed - 1, '\0');
  WideCharToMultiByte(CP_UTF8, 0, wide, -1, result.data(), size_needed,
                      nullptr, nullptr);
  return result;
}

std::string ToLowerAscii(std::string value) {
  std::transform(value.begin(), value.end(), value.begin(),
                 [](unsigned char ch) { return static_cast<char>(std::tolower(ch)); });
  return value;
}

bool ContainsAny(const std::string& haystack,
                 const std::vector<const char*>& needles) {
  for (const char* needle : needles) {
    if (haystack.find(needle) != std::string::npos) {
      return true;
    }
  }
  return false;
}

bool IsUsbOrRndisAdapter(const std::string& name_lower,
                         const std::string& desc_lower,
                         DWORD if_type) {
  if (if_type == IF_TYPE_SOFTWARE_LOOPBACK) return false;
  static const std::vector<const char*> kUsbKeywords = {
      "rndis",
      "remote ndis",
      "usb",
      "android",
      "tether",
      "apple mobile device ethernet",
      "asix",
      "rtl815",
      "cdc ncm",
      "cdc ecm",
  };
  return ContainsAny(name_lower, kUsbKeywords) ||
         ContainsAny(desc_lower, kUsbKeywords);
}

bool IsBluetoothPanAdapter(const std::string& name_lower,
                           const std::string& desc_lower) {
  static const std::vector<const char*> kBtPanKeywords = {
      "bthpan",
      "bluetooth device (personal area network)",
      "bluetooth pan",
      "personal area network",
  };
  return ContainsAny(name_lower, kBtPanKeywords) ||
         ContainsAny(desc_lower, kBtPanKeywords);
}

bool IsVirtualAdapter(const std::string& name_lower,
                      const std::string& desc_lower) {
  static const std::vector<const char*> kVirtualKeywords = {
      "hyper-v",
      "vethernet",
      "wsl",
      "vmware",
      "virtualbox",
      "virtual ethernet",
      "virtual adapter",
      "tap-windows",
      "tap-win",
      "tap0",
      "wintun",
      "tun0",
      "wireguard",
      "zerotier",
      "tailscale",
      "nordlynx",
      "docker",
      "teredo",
      "isatap",
      "6to4",
      "npcap",
      "loopback",
  };
  return ContainsAny(name_lower, kVirtualKeywords) ||
         ContainsAny(desc_lower, kVirtualKeywords);
}

bool IsUsableIpv4(const std::string& ip) {
  if (ip.empty() || ip == "0.0.0.0") return false;
  if (ip.rfind("127.", 0) == 0) return false;
  if (ip.rfind("169.254.", 0) == 0) return false;
  return true;
}

}  // namespace

int ComputeOptimalStreamCount(int64_t link_speed_mbps, bool is_usb, bool is_wifi,
                              bool is_bluetooth_pan) {
  if (is_bluetooth_pan) return 1;
  if (is_usb && link_speed_mbps >= 400) return 8;
  if (link_speed_mbps >= 500) return 8;
  if (is_wifi && link_speed_mbps >= 150) return 4;
  if (is_wifi || is_usb) return 2;
  return 4;
}

bool HasActiveInternetRoute() {
  DWORD best_if = 0;
  IN_ADDR dst{};
  if (InetPtonA(AF_INET, "1.1.1.1", &dst) != 1) {
    return false;
  }
  return GetBestInterface(dst.S_un.S_addr, &best_if) == NO_ERROR &&
         best_if != 0;
}

std::vector<NetworkAdapterInfo> EnumerateActiveNetworkAdapters() {
  std::vector<NetworkAdapterInfo> adapters;

  ULONG buffer_size = 16 * 1024;
  std::vector<BYTE> buffer;
  DWORD rc = ERROR_BUFFER_OVERFLOW;
  const ULONG flags = GAA_FLAG_SKIP_ANYCAST | GAA_FLAG_SKIP_MULTICAST |
                      GAA_FLAG_SKIP_DNS_SERVER;

  for (int attempt = 0; attempt < 3; ++attempt) {
    buffer.resize(buffer_size);
    rc = GetAdaptersAddresses(
        AF_INET, flags, nullptr,
        reinterpret_cast<PIP_ADAPTER_ADDRESSES>(buffer.data()), &buffer_size);
    if (rc != ERROR_BUFFER_OVERFLOW) break;
  }

  if (rc != NO_ERROR) {
    return adapters;
  }

  std::vector<bool> is_virtual_flags;
  for (PIP_ADAPTER_ADDRESSES adapter =
           reinterpret_cast<PIP_ADAPTER_ADDRESSES>(buffer.data());
       adapter != nullptr; adapter = adapter->Next) {
    if (adapter->OperStatus != IfOperStatusUp) continue;
    if (adapter->IfType == IF_TYPE_SOFTWARE_LOOPBACK) continue;

    std::string name = WideToUtf8(adapter->FriendlyName);
    std::string description = WideToUtf8(adapter->Description);
    std::string name_lower = ToLowerAscii(name);
    std::string desc_lower = ToLowerAscii(description);

    const bool is_wifi = adapter->IfType == IF_TYPE_IEEE80211;
    const bool is_bluetooth_pan = IsBluetoothPanAdapter(name_lower, desc_lower);
    const bool is_usb =
        !is_bluetooth_pan &&
        IsUsbOrRndisAdapter(name_lower, desc_lower, adapter->IfType);
    const bool is_virtual = IsVirtualAdapter(name_lower, desc_lower);
    const bool is_ethernet_or_wifi =
        is_wifi || adapter->IfType == IF_TYPE_ETHERNET_CSMACD || is_usb ||
        is_bluetooth_pan;
    if (!is_ethernet_or_wifi) continue;

    int64_t link_speed_mbps = 0;
    if (adapter->TransmitLinkSpeed !=
        (std::numeric_limits<ULONG64>::max)()) {
      link_speed_mbps =
          static_cast<int64_t>(adapter->TransmitLinkSpeed / 1000000ULL);
    }

    for (PIP_ADAPTER_UNICAST_ADDRESS unicast = adapter->FirstUnicastAddress;
         unicast != nullptr; unicast = unicast->Next) {
      if (!unicast->Address.lpSockaddr ||
          unicast->Address.lpSockaddr->sa_family != AF_INET) {
        continue;
      }

      char ip_buf[INET_ADDRSTRLEN]{};
      auto* sockaddr_in =
          reinterpret_cast<SOCKADDR_IN*>(unicast->Address.lpSockaddr);
      if (!InetNtopA(AF_INET, &sockaddr_in->sin_addr, ip_buf,
                     sizeof(ip_buf))) {
        continue;
      }

      std::string ip(ip_buf);
      if (!IsUsableIpv4(ip)) continue;

      NetworkAdapterInfo info;
      info.name = name;
      info.description = description;
      info.ip = ip;
      info.link_speed_mbps = link_speed_mbps;
      info.is_usb = is_usb;
      info.is_wifi = is_wifi;
      info.is_bluetooth_pan = is_bluetooth_pan;
      info.recommended_stream_count = ComputeOptimalStreamCount(
          link_speed_mbps, is_usb, is_wifi, is_bluetooth_pan);
      info.is_recommended_fast_path = false;
      adapters.push_back(std::move(info));
      is_virtual_flags.push_back(is_virtual);
    }
  }

  bool any_usb = false;
  for (size_t i = 0; i < adapters.size(); ++i) {
    if (adapters[i].is_usb && !is_virtual_flags[i]) {
      adapters[i].is_recommended_fast_path = true;
      any_usb = true;
    }
  }

  if (!any_usb && !adapters.empty()) {
    size_t best_index = 0;
    for (size_t i = 1; i < adapters.size(); ++i) {
      const auto& candidate = adapters[i];
      const auto& best = adapters[best_index];
      const bool cand_virtual = is_virtual_flags[i];
      const bool best_virtual = is_virtual_flags[best_index];
      if (cand_virtual != best_virtual) {
        if (!cand_virtual) best_index = i;
        continue;
      }
      if (candidate.link_speed_mbps > best.link_speed_mbps ||
          (candidate.link_speed_mbps == best.link_speed_mbps &&
           candidate.is_wifi && !best.is_wifi)) {
        best_index = i;
      }
    }
    adapters[best_index].is_recommended_fast_path = true;
  }

  std::sort(adapters.begin(), adapters.end(),
            [](const NetworkAdapterInfo& a, const NetworkAdapterInfo& b) {
              if (a.is_recommended_fast_path != b.is_recommended_fast_path) {
                return a.is_recommended_fast_path > b.is_recommended_fast_path;
              }
              if (a.is_usb != b.is_usb) {
                return a.is_usb > b.is_usb;
              }
              if (a.link_speed_mbps != b.link_speed_mbps) {
                return a.link_speed_mbps > b.link_speed_mbps;
              }
              if (a.is_wifi != b.is_wifi) {
                return a.is_wifi > b.is_wifi;
              }
              return a.name < b.name;
            });

  return adapters;
}

flutter::EncodableList GetNetworkAdaptersEncodable() {
  flutter::EncodableList list;
  const auto adapters = EnumerateActiveNetworkAdapters();
  list.reserve(adapters.size());
  for (const auto& info : adapters) {
    flutter::EncodableMap map;
    map[flutter::EncodableValue("name")] = flutter::EncodableValue(info.name);
    map[flutter::EncodableValue("description")] =
        flutter::EncodableValue(info.description);
    map[flutter::EncodableValue("ip")] = flutter::EncodableValue(info.ip);
    map[flutter::EncodableValue("linkSpeedMbps")] =
        flutter::EncodableValue(info.link_speed_mbps);
    map[flutter::EncodableValue("isUsb")] =
        flutter::EncodableValue(info.is_usb);
    map[flutter::EncodableValue("isWifi")] =
        flutter::EncodableValue(info.is_wifi);
    map[flutter::EncodableValue("isBluetoothPan")] =
        flutter::EncodableValue(info.is_bluetooth_pan);
    map[flutter::EncodableValue("recommendedStreamCount")] =
        flutter::EncodableValue(info.recommended_stream_count);
    map[flutter::EncodableValue("isRecommendedFastPath")] =
        flutter::EncodableValue(info.is_recommended_fast_path);
    list.push_back(flutter::EncodableValue(map));
  }
  return list;
}

bool OpenMobileHotspotSettings() {
  HINSTANCE h = ShellExecuteW(nullptr, L"open",
                              L"ms-settings:network-mobilehotspot", nullptr,
                              nullptr, SW_SHOWNORMAL);
  return reinterpret_cast<INT_PTR>(h) > 32;
}

namespace {

bool IsBluetoothRadioAvailableAndOn() {
  BLUETOOTH_FIND_RADIO_PARAMS params{};
  params.dwSize = sizeof(params);
  HANDLE radio = nullptr;
  HBLUETOOTH_RADIO_FIND find = BluetoothFindFirstRadio(&params, &radio);
  if (!find) {
    return false;
  }
  bool any_radio = (radio != nullptr);
  if (radio != nullptr) {
    CloseHandle(radio);
  }
  BluetoothFindRadioClose(find);
  return any_radio;
}

bool IsWindowsHotspotActive() {
  ULONG buffer_size = 16 * 1024;
  std::vector<BYTE> buffer;
  DWORD rc = ERROR_BUFFER_OVERFLOW;
  const ULONG flags = GAA_FLAG_SKIP_ANYCAST | GAA_FLAG_SKIP_MULTICAST |
                      GAA_FLAG_SKIP_DNS_SERVER;
  for (int attempt = 0; attempt < 3; ++attempt) {
    buffer.resize(buffer_size);
    rc = GetAdaptersAddresses(
        AF_INET, flags, nullptr,
        reinterpret_cast<PIP_ADAPTER_ADDRESSES>(buffer.data()), &buffer_size);
    if (rc != ERROR_BUFFER_OVERFLOW) break;
  }
  if (rc != NO_ERROR) return false;

  for (PIP_ADAPTER_ADDRESSES adapter =
           reinterpret_cast<PIP_ADAPTER_ADDRESSES>(buffer.data());
       adapter != nullptr; adapter = adapter->Next) {
    if (adapter->OperStatus != IfOperStatusUp) continue;
    std::string desc_lower = ToLowerAscii(WideToUtf8(adapter->Description));
    const bool is_wifi_direct_ap =
        desc_lower.find("wi-fi direct virtual adapter") != std::string::npos ||
        desc_lower.find("hosted network") != std::string::npos;
    if (!is_wifi_direct_ap) continue;
    for (PIP_ADAPTER_UNICAST_ADDRESS unicast = adapter->FirstUnicastAddress;
         unicast != nullptr; unicast = unicast->Next) {
      if (!unicast->Address.lpSockaddr ||
          unicast->Address.lpSockaddr->sa_family != AF_INET) {
        continue;
      }
      char ip_buf[INET_ADDRSTRLEN]{};
      auto* sin = reinterpret_cast<SOCKADDR_IN*>(unicast->Address.lpSockaddr);
      if (InetNtopA(AF_INET, &sin->sin_addr, ip_buf, sizeof(ip_buf))) {
        std::string ip(ip_buf);
        if (IsUsableIpv4(ip)) {
          return true;
        }
      }
    }
  }
  return false;
}

bool ReadPrivacyConsentAllowed(const wchar_t* capability_subkey) {
  // Check both HKLM and HKCU ConsentStore; default to true only if key is
  // absent (older Windows builds). Explicit "Deny" always returns false.
  wchar_t path[256]{};
  swprintf_s(path, _countof(path),
             L"Software\\Microsoft\\Windows\\CurrentVersion\\CapabilityAccessManager\\ConsentStore\\%s",
             capability_subkey);

  auto check_hive = [&](HKEY hive) -> int {
    HKEY key = nullptr;
    if (RegOpenKeyExW(hive, path, 0, KEY_READ, &key) != ERROR_SUCCESS) {
      return -1;
    }
    wchar_t val[64]{};
    DWORD type = 0;
    DWORD size = sizeof(val);
    int result = -1;
    if (RegQueryValueExW(key, L"Value", nullptr, &type,
                         reinterpret_cast<LPBYTE>(val), &size) == ERROR_SUCCESS &&
        type == REG_SZ) {
      std::string lower = ToLowerAscii(WideToUtf8(val));
      result = (lower == "deny") ? 0 : 1;
    }
    RegCloseKey(key);
    return result;
  };

  int hklm = check_hive(HKEY_LOCAL_MACHINE);
  if (hklm == 0) return false;
  int hkcu = check_hive(HKEY_CURRENT_USER);
  if (hkcu == 0) return false;
  return true;
}

bool AreWindowsNotificationsEnabled() {
  HKEY key = nullptr;
  const wchar_t* path =
      L"Software\\Microsoft\\Windows\\CurrentVersion\\PushNotifications";
  if (RegOpenKeyExW(HKEY_CURRENT_USER, path, 0, KEY_READ, &key) !=
      ERROR_SUCCESS) {
    return true;
  }
  DWORD enabled = 1;
  DWORD type = 0;
  DWORD size = sizeof(enabled);
  if (RegQueryValueExW(key, L"ToastEnabled", nullptr, &type,
                       reinterpret_cast<LPBYTE>(&enabled), &size) ==
          ERROR_SUCCESS &&
      type == REG_DWORD) {
    RegCloseKey(key);
    return enabled != 0;
  }
  RegCloseKey(key);
  return true;
}

std::string GetNetworkCategory() {
  const HRESULT hr_init = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
  const bool should_uninit = SUCCEEDED(hr_init);
  if (FAILED(hr_init) && hr_init != RPC_E_CHANGED_MODE) {
    return "unknown";
  }

  std::string result = "unknown";
  INetworkListManager* nlm = nullptr;
  if (SUCCEEDED(CoCreateInstance(CLSID_NetworkListManager, nullptr, CLSCTX_ALL,
                                 IID_INetworkListManager,
                                 reinterpret_cast<void**>(&nlm))) &&
      nlm != nullptr) {
    IEnumNetworks* networks = nullptr;
    if (SUCCEEDED(nlm->GetNetworks(NLM_ENUM_NETWORK_CONNECTED, &networks)) &&
        networks != nullptr) {
      bool saw_private = false;
      bool saw_public = false;
      bool saw_domain = false;
      INetwork* network = nullptr;
      ULONG fetched = 0;
      while (networks->Next(1, &network, &fetched) == S_OK && fetched == 1 &&
             network != nullptr) {
        NLM_NETWORK_CATEGORY cat = NLM_NETWORK_CATEGORY_PUBLIC;
        if (SUCCEEDED(network->GetCategory(&cat))) {
          if (cat == NLM_NETWORK_CATEGORY_DOMAIN_AUTHENTICATED) {
            saw_domain = true;
          } else if (cat == NLM_NETWORK_CATEGORY_PRIVATE) {
            saw_private = true;
          } else if (cat == NLM_NETWORK_CATEGORY_PUBLIC) {
            saw_public = true;
          }
        }
        network->Release();
        network = nullptr;
      }
      networks->Release();
      if (saw_domain) {
        result = "domain";
      } else if (saw_private) {
        result = "private";
      } else if (saw_public) {
        result = "public";
      }
    }
    nlm->Release();
  }

  if (should_uninit) {
    CoUninitialize();
  }
  return result;
}

}  // namespace

flutter::EncodableMap GetWindowsHardwareStateEncodable() {
  const auto adapters = EnumerateActiveNetworkAdapters();
  bool wifi_enabled = false;
  bool usb_enabled = false;
  bool lan_enabled = false;
  bool bt_pan_enabled = false;
  int max_streams = 2;
  for (const auto& a : adapters) {
    if (a.is_wifi) wifi_enabled = true;
    if (a.is_usb) usb_enabled = true;
    if (a.is_bluetooth_pan) bt_pan_enabled = true;
    if (a.recommended_stream_count > max_streams) {
      max_streams = a.recommended_stream_count;
    }
    lan_enabled = true;
  }
  const bool has_internet = HasActiveInternetRoute();
  const bool hotspot_enabled = IsWindowsHotspotActive();
  const bool bt_enabled = IsBluetoothRadioAvailableAndOn();
  const bool camera_allowed = ReadPrivacyConsentAllowed(L"webcam");
  const bool mic_allowed = ReadPrivacyConsentAllowed(L"microphone");
  const bool notif_allowed = AreWindowsNotificationsEnabled();
  const std::string network_category = GetNetworkCategory();

  flutter::EncodableMap perms;
  perms[flutter::EncodableValue("storage")] = flutter::EncodableValue(true);
  perms[flutter::EncodableValue("nearbyDevices")] =
      flutter::EncodableValue(wifi_enabled || bt_enabled || hotspot_enabled);
  perms[flutter::EncodableValue("localNetwork")] =
      flutter::EncodableValue(lan_enabled || wifi_enabled || hotspot_enabled);
  perms[flutter::EncodableValue("bluetooth")] =
      flutter::EncodableValue(bt_enabled);
  perms[flutter::EncodableValue("camera")] =
      flutter::EncodableValue(camera_allowed);
  perms[flutter::EncodableValue("microphone")] =
      flutter::EncodableValue(mic_allowed);
  perms[flutter::EncodableValue("notifications")] =
      flutter::EncodableValue(notif_allowed);

  flutter::EncodableMap hw;
  hw[flutter::EncodableValue("wifiEnabled")] =
      flutter::EncodableValue(wifi_enabled);
  hw[flutter::EncodableValue("lanEnabled")] =
      flutter::EncodableValue(lan_enabled);
  hw[flutter::EncodableValue("usbEnabled")] =
      flutter::EncodableValue(usb_enabled);
  hw[flutter::EncodableValue("hotspotEnabled")] =
      flutter::EncodableValue(hotspot_enabled);
  hw[flutter::EncodableValue("bluetoothEnabled")] =
      flutter::EncodableValue(bt_enabled);
  hw[flutter::EncodableValue("bluetoothPanEnabled")] =
      flutter::EncodableValue(bt_pan_enabled);
  hw[flutter::EncodableValue("hasInternet")] =
      flutter::EncodableValue(has_internet);
  hw[flutter::EncodableValue("recommendedStreamCount")] =
      flutter::EncodableValue(max_streams);
  hw[flutter::EncodableValue("networkCategory")] =
      flutter::EncodableValue(network_category);

  flutter::EncodableMap root;
  root[flutter::EncodableValue("permissions")] = flutter::EncodableValue(perms);
  root[flutter::EncodableValue("hardware")] = flutter::EncodableValue(hw);
  return root;
}

bool OpenWindowsSettingsPage(const std::string& page) {
  const std::string key = ToLowerAscii(page);
  const wchar_t* uri = nullptr;
  if (key == "wifi") {
    uri = L"ms-settings:network-wifi";
  } else if (key == "bluetooth" || key == "bt") {
    uri = L"ms-settings:bluetooth";
  } else if (key == "hotspot") {
    uri = L"ms-settings:network-mobilehotspot";
  } else if (key == "camera") {
    uri = L"ms-settings:privacy-webcam";
  } else if (key == "microphone" || key == "mic") {
    uri = L"ms-settings:privacy-microphone";
  } else if (key == "notifications") {
    uri = L"ms-settings:notifications";
  } else if (key == "firewall" || key == "network" || key == "lan") {
    uri = L"ms-settings:network-status";
  } else if (key == "storage") {
    uri = L"ms-settings:storagesense";
  } else if (key == "cast" || key == "wirelessdisplay") {
    uri = L"ms-settings:connecteddevices";
  } else if (key == "projection") {
    uri = L"ms-settings:project";
  } else if (key == "nearby") {
    uri = L"ms-settings:crossdevice";
  } else if (key == "bttether") {
    uri = L"ms-settings:network-ethernet";
  }
  if (uri == nullptr) {
    return false;
  }
  HINSTANCE h = ShellExecuteW(nullptr, L"open", uri, nullptr, nullptr,
                              SW_SHOWNORMAL);
  return reinterpret_cast<INT_PTR>(h) > 32;
}
