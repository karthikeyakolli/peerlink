#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <winsock2.h>
#include <ws2tcpip.h>
#include <iphlpapi.h>
#include <shellapi.h>

#include "windows_network_accel.h"

#include <algorithm>
#include <cctype>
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

bool IsVirtualAdapter(const std::string& name_lower,
                      const std::string& desc_lower) {
  static const std::vector<const char*> kVirtualKeywords = {
      "hyper-v",
      "vethernet",
      "wsl",
      "vmware",
      "virtualbox",
      "tap",
      "tun",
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
    const bool is_usb =
        IsUsbOrRndisAdapter(name_lower, desc_lower, adapter->IfType);
    const bool is_virtual = IsVirtualAdapter(name_lower, desc_lower);
    const bool is_ethernet_or_wifi =
        is_wifi || adapter->IfType == IF_TYPE_ETHERNET_CSMACD || is_usb;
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
      info.is_recommended_fast_path = false;
      adapters.push_back(std::move(info));
      is_virtual_flags.push_back(is_virtual);
    }
  }

  bool any_usb = false;
  for (auto& adapter : adapters) {
    if (adapter.is_usb) {
      adapter.is_recommended_fast_path = true;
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
