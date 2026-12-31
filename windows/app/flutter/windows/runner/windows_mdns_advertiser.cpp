#include "windows_mdns_advertiser.h"

#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif

#include <winsock2.h>
#include <ws2tcpip.h>
#include <iphlpapi.h>
#include <windows.h>

#include <algorithm>
#include <cctype>
#include <chrono>
#include <cstring>
#include <vector>

namespace {

constexpr char kMdnsMulticastAddr[] = "224.0.0.251";
constexpr char kServiceType[] = "_peerlink._tcp.local.";
constexpr char kLocalSuffix[] = ".local.";
constexpr uint16_t kTypeA = 1;
constexpr uint16_t kTypePtr = 12;
constexpr uint16_t kTypeTxt = 16;
constexpr uint16_t kTypeSrv = 33;
constexpr uint16_t kTypeAny = 255;
constexpr uint16_t kClassIn = 0x0001;
constexpr uint16_t kClassInFlush = 0x8001;

constexpr size_t kDnsHeaderSize = 12;
constexpr size_t kMaxRecvBytes = 2048;
constexpr int kMaxCompressionJumps = 16;

const uintptr_t kInvalidSocketVal = static_cast<uintptr_t>(INVALID_SOCKET);

std::string ToLowerAscii(const std::string& input) {
  std::string out = input;
  std::transform(out.begin(), out.end(), out.begin(), [](unsigned char c) {
    return static_cast<char>(std::tolower(c));
  });
  return out;
}

std::string SanitizeDnsLabel(const std::string& raw) {
  std::string out;
  out.reserve(std::min<size_t>(raw.size(), 63));
  for (unsigned char c : raw) {
    if (out.size() >= 63) break;
    if (std::isalnum(c) || c == '-') {
      out.push_back(static_cast<char>(c));
    } else if (c == ' ' || c == '_') {
      out.push_back('-');
    }
  }
  while (!out.empty() && out.front() == '-') out.erase(out.begin());
  while (!out.empty() && out.back() == '-') out.pop_back();
  if (out.empty()) return "peerlink-windows";
  return out;
}

std::string GetLocalHostnameLabel() {
  char buf[256]{};
  if (gethostname(buf, sizeof(buf) - 1) != 0) {
    return "peerlink-windows";
  }
  std::string name(buf);
  const size_t dot = name.find('.');
  if (dot != std::string::npos) {
    name.resize(dot);
  }
  return SanitizeDnsLabel(name);
}

std::string WideToUtf8(const wchar_t* wide) {
  if (!wide || wide[0] == L'\0') return {};
  int size_needed =
      WideCharToMultiByte(CP_UTF8, 0, wide, -1, nullptr, 0, nullptr, nullptr);
  if (size_needed <= 1) return {};
  std::string out(size_needed - 1, '\0');
  WideCharToMultiByte(CP_UTF8, 0, wide, -1, out.data(), size_needed, nullptr,
                      nullptr);
  return out;
}

bool IsVirtualAdapter(const std::string& name_lower,
                      const std::string& desc_lower) {
  static const char* kVirtualKeywords[] = {
      "vethernet", "wsl",      "hyper-v",   "vmware",   "virtualbox",
      "tailscale", "wireguard", "zerotier", "docker",   "loopback",
  };
  for (const char* kw : kVirtualKeywords) {
    if (name_lower.find(kw) != std::string::npos ||
        desc_lower.find(kw) != std::string::npos) {
      return true;
    }
  }
  return false;
}

bool IsUsableIpv4Nbo(uint32_t addr_nbo) {
  if (addr_nbo == 0) return false;
  const uint32_t addr_hbo = ntohl(addr_nbo);
  if ((addr_hbo & 0xFF000000U) == 0x7F000000U) return false;  // 127.0.0.0/8
  if ((addr_hbo & 0xFFFF0000U) == 0xA9FE0000U) return false;  // 169.254.0.0/16
  return true;
}

uint32_t ResolveLocalIpv4Nbo() {
  // Prefer active, non-virtual physical/LAN adapters via GetAdaptersAddresses.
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

  if (rc == NO_ERROR) {
    for (PIP_ADAPTER_ADDRESSES adapter =
             reinterpret_cast<PIP_ADAPTER_ADDRESSES>(buffer.data());
         adapter != nullptr; adapter = adapter->Next) {
      if (adapter->OperStatus != IfOperStatusUp) continue;
      if (adapter->IfType == IF_TYPE_SOFTWARE_LOOPBACK) continue;

      const std::string name_lower =
          ToLowerAscii(WideToUtf8(adapter->FriendlyName));
      const std::string desc_lower =
          ToLowerAscii(WideToUtf8(adapter->Description));
      if (IsVirtualAdapter(name_lower, desc_lower)) continue;

      for (PIP_ADAPTER_UNICAST_ADDRESS unicast = adapter->FirstUnicastAddress;
           unicast != nullptr; unicast = unicast->Next) {
        if (!unicast->Address.lpSockaddr ||
            unicast->Address.lpSockaddr->sa_family != AF_INET) {
          continue;
        }
        const auto* sin =
            reinterpret_cast<const sockaddr_in*>(unicast->Address.lpSockaddr);
        const uint32_t addr_nbo = sin->sin_addr.s_addr;
        if (IsUsableIpv4Nbo(addr_nbo)) {
          return addr_nbo;
        }
      }
    }
  }

  // Fallback: outbound UDP connect trick selects the primary local interface
  // IPv4 address without sending any traffic on the wire.
  SOCKET probe = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);
  if (probe != INVALID_SOCKET) {
    sockaddr_in remote{};
    remote.sin_family = AF_INET;
    remote.sin_port = htons(53);
    inet_pton(AF_INET, "8.8.8.8", &remote.sin_addr);

    if (connect(probe, reinterpret_cast<const sockaddr*>(&remote),
                sizeof(remote)) == 0) {
      sockaddr_in local{};
      int local_len = sizeof(local);
      if (getsockname(probe, reinterpret_cast<sockaddr*>(&local), &local_len) ==
          0) {
        const uint32_t addr_nbo = local.sin_addr.s_addr;
        if (IsUsableIpv4Nbo(addr_nbo)) {
          closesocket(probe);
          return addr_nbo;
        }
      }
    }
    closesocket(probe);
  }

  // Fallback for LAN-only / offline machines without a default route.
  char hostname[256]{};
  if (gethostname(hostname, sizeof(hostname) - 1) == 0) {
    addrinfo hints{};
    hints.ai_family = AF_INET;
    hints.ai_socktype = SOCK_DGRAM;
    addrinfo* res = nullptr;
    if (getaddrinfo(hostname, nullptr, &hints, &res) == 0 && res != nullptr) {
      for (addrinfo* p = res; p != nullptr; p = p->ai_next) {
        const auto* sin = reinterpret_cast<const sockaddr_in*>(p->ai_addr);
        const uint32_t addr_nbo = sin->sin_addr.s_addr;
        if (IsUsableIpv4Nbo(addr_nbo)) {
          freeaddrinfo(res);
          return addr_nbo;
        }
      }
      freeaddrinfo(res);
    }
  }
  return 0;
}

void AppendU16(std::vector<uint8_t>& out, uint16_t value) {
  out.push_back(static_cast<uint8_t>((value >> 8) & 0xFF));
  out.push_back(static_cast<uint8_t>(value & 0xFF));
}

void AppendU32(std::vector<uint8_t>& out, uint32_t value) {
  out.push_back(static_cast<uint8_t>((value >> 24) & 0xFF));
  out.push_back(static_cast<uint8_t>((value >> 16) & 0xFF));
  out.push_back(static_cast<uint8_t>((value >> 8) & 0xFF));
  out.push_back(static_cast<uint8_t>(value & 0xFF));
}

void EncodeDnsName(std::vector<uint8_t>& out, const std::string& name) {
  size_t pos = 0;
  while (pos < name.size()) {
    size_t dot = name.find('.', pos);
    if (dot == std::string::npos) dot = name.size();
    const size_t label_len = dot - pos;
    if (label_len > 0 && label_len <= 63) {
      out.push_back(static_cast<uint8_t>(label_len));
      out.insert(out.end(), name.begin() + static_cast<std::ptrdiff_t>(pos),
                 name.begin() + static_cast<std::ptrdiff_t>(dot));
    }
    pos = dot + 1;
  }
  out.push_back(0x00);
}

void AppendRrHeader(std::vector<uint8_t>& out, const std::string& owner_name,
                    uint16_t type, uint16_t rr_class, uint32_t ttl_seconds) {
  EncodeDnsName(out, owner_name);
  AppendU16(out, type);
  AppendU16(out, rr_class);
  AppendU32(out, ttl_seconds);
}

void AppendTxtString(std::vector<uint8_t>& rdata, const std::string& entry) {
  const size_t len = std::min<size_t>(entry.size(), 255);
  rdata.push_back(static_cast<uint8_t>(len));
  rdata.insert(rdata.end(), entry.begin(),
               entry.begin() + static_cast<std::ptrdiff_t>(len));
}

std::vector<uint8_t> BuildAnnouncementPacket(const std::string& instance_name,
                                             const std::string& host_name,
                                             uint16_t service_port,
                                             uint32_t local_ipv4_nbo,
                                             uint32_t ttl_seconds) {
  const std::string instance_fqdn = instance_name + "." + kServiceType;
  const std::string host_fqdn = host_name + kLocalSuffix;
  const uint16_t answer_count = (local_ipv4_nbo != 0) ? 4 : 3;

  std::vector<uint8_t> pkt;
  pkt.reserve(256);

  // DNS header (RFC 6762 Section 18): ID=0, QR=1, AA=1, QDCOUNT=0.
  AppendU16(pkt, 0x0000);
  AppendU16(pkt, 0x8400);
  AppendU16(pkt, 0x0000);
  AppendU16(pkt, answer_count);
  AppendU16(pkt, 0x0000);
  AppendU16(pkt, 0x0000);

  // 1. PTR: _peerlink._tcp.local. -> <instance>._peerlink._tcp.local.
  {
    std::vector<uint8_t> rdata;
    EncodeDnsName(rdata, instance_fqdn);
    AppendRrHeader(pkt, kServiceType, kTypePtr, kClassIn, ttl_seconds);
    AppendU16(pkt, static_cast<uint16_t>(rdata.size()));
    pkt.insert(pkt.end(), rdata.begin(), rdata.end());
  }

  // 2. SRV: <instance>._peerlink._tcp.local. -> <host>.local.:<port>
  {
    std::vector<uint8_t> rdata;
    AppendU16(rdata, 0);             // priority
    AppendU16(rdata, 0);             // weight
    AppendU16(rdata, service_port);  // port
    EncodeDnsName(rdata, host_fqdn);
    AppendRrHeader(pkt, instance_fqdn, kTypeSrv, kClassInFlush, ttl_seconds);
    AppendU16(pkt, static_cast<uint16_t>(rdata.size()));
    pkt.insert(pkt.end(), rdata.begin(), rdata.end());
  }

  // 3. TXT: <instance>._peerlink._tcp.local. -> v=1, os=windows, hb=8766
  {
    std::vector<uint8_t> rdata;
    AppendTxtString(rdata, "v=1");
    AppendTxtString(rdata, "os=windows");
    AppendTxtString(rdata, "hb=8766");
    AppendRrHeader(pkt, instance_fqdn, kTypeTxt, kClassInFlush, ttl_seconds);
    AppendU16(pkt, static_cast<uint16_t>(rdata.size()));
    pkt.insert(pkt.end(), rdata.begin(), rdata.end());
  }

  // 4. A: <host>.local. -> local IPv4 address
  if (local_ipv4_nbo != 0) {
    AppendRrHeader(pkt, host_fqdn, kTypeA, kClassInFlush, ttl_seconds);
    AppendU16(pkt, 4);
    const auto* bytes = reinterpret_cast<const uint8_t*>(&local_ipv4_nbo);
    pkt.insert(pkt.end(), bytes, bytes + 4);
  }

  return pkt;
}

bool DecodeDnsName(const uint8_t* pkt, size_t pkt_len, size_t offset,
                   std::string& out_name, size_t& out_next_offset) {
  out_name.clear();
  size_t cur = offset;
  bool jumped = false;
  int jumps = 0;

  while (cur < pkt_len) {
    const uint8_t len = pkt[cur];
    if (len == 0) {
      if (!jumped) out_next_offset = cur + 1;
      if (!out_name.empty()) out_name.push_back('.');
      return true;
    }
    if ((len & 0xC0) == 0xC0) {
      if (cur + 1 >= pkt_len) return false;
      if (++jumps > kMaxCompressionJumps) return false;
      const size_t ptr =
          (static_cast<size_t>(len & 0x3F) << 8) | pkt[cur + 1];
      if (ptr >= pkt_len) return false;
      if (!jumped) {
        out_next_offset = cur + 2;
        jumped = true;
      }
      cur = ptr;
      continue;
    }
    if ((len & 0xC0) != 0) return false;
    ++cur;
    if (cur + len > pkt_len) return false;
    if (!out_name.empty()) out_name.push_back('.');
    out_name.append(reinterpret_cast<const char*>(pkt + cur), len);
    cur += len;
  }
  return false;
}

bool IsPtrQueryForService(const uint8_t* pkt, size_t pkt_len,
                          const std::string& target_service_lower) {
  if (pkt_len < kDnsHeaderSize) return false;
  const uint16_t flags = (static_cast<uint16_t>(pkt[2]) << 8) | pkt[3];
  // Ignore responses (QR == 1).
  if ((flags & 0x8000) != 0) return false;

  const uint16_t qdcount = (static_cast<uint16_t>(pkt[4]) << 8) | pkt[5];
  size_t offset = kDnsHeaderSize;
  for (uint16_t i = 0; i < qdcount; ++i) {
    std::string qname;
    size_t next_offset = offset;
    if (!DecodeDnsName(pkt, pkt_len, offset, qname, next_offset)) {
      return false;
    }
    if (next_offset + 4 > pkt_len) return false;
    const uint16_t qtype =
        (static_cast<uint16_t>(pkt[next_offset]) << 8) | pkt[next_offset + 1];
    offset = next_offset + 4;

    if ((qtype == kTypePtr || qtype == kTypeAny) &&
        ToLowerAscii(qname) == target_service_lower) {
      return true;
    }
  }
  return false;
}

}  // namespace

WindowsMdnsAdvertiser::WindowsMdnsAdvertiser() : socket_(kInvalidSocketVal) {}

WindowsMdnsAdvertiser::~WindowsMdnsAdvertiser() { Stop(); }

bool WindowsMdnsAdvertiser::IsRunning() const { return running_.load(); }

bool WindowsMdnsAdvertiser::Start(uint16_t service_port,
                                  const std::string& instance_name) {
  if (running_.load()) return true;

  {
    std::lock_guard<std::mutex> lock(mutex_);
    if (!wsa_initialized_) {
      WSADATA wsa_data{};
      if (WSAStartup(MAKEWORD(2, 2), &wsa_data) != 0) {
        return false;
      }
      wsa_initialized_ = true;
    }
  }

  const std::string resolved_host_name = GetLocalHostnameLabel();
  const std::string resolved_instance_name =
      instance_name.empty() ? resolved_host_name
                            : SanitizeDnsLabel(instance_name);
  const uint32_t initial_ipv4 = ResolveLocalIpv4Nbo();
  {
    std::lock_guard<std::mutex> lock(mutex_);
    service_port_ = service_port;
    host_name_ = resolved_host_name;
    instance_name_ = resolved_instance_name;
    local_ipv4_nbo_ = initial_ipv4;
    multicast_joined_ = false;
  }

  SOCKET sock = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);
  if (sock == INVALID_SOCKET) {
    std::lock_guard<std::mutex> lock(mutex_);
    if (wsa_initialized_) {
      WSACleanup();
      wsa_initialized_ = false;
    }
    return false;
  }

  BOOL reuse = TRUE;
  setsockopt(sock, SOL_SOCKET, SO_REUSEADDR,
             reinterpret_cast<const char*>(&reuse), sizeof(reuse));

  sockaddr_in bind_addr{};
  bind_addr.sin_family = AF_INET;
  bind_addr.sin_addr.s_addr = htonl(INADDR_ANY);
  bind_addr.sin_port = htons(kMdnsPort);
  if (bind(sock, reinterpret_cast<const sockaddr*>(&bind_addr),
           sizeof(bind_addr)) != 0) {
    closesocket(sock);
    std::lock_guard<std::mutex> lock(mutex_);
    if (wsa_initialized_) {
      WSACleanup();
      wsa_initialized_ = false;
    }
    return false;
  }

  ip_mreq mreq{};
  inet_pton(AF_INET, kMdnsMulticastAddr, &mreq.imr_multiaddr);
  mreq.imr_interface.s_addr = (initial_ipv4 != 0) ? initial_ipv4 : htonl(INADDR_ANY);
  bool joined = false;
  if (setsockopt(sock, IPPROTO_IP, IP_ADD_MEMBERSHIP,
                 reinterpret_cast<const char*>(&mreq),
                 sizeof(mreq)) == 0) {
    joined = true;
  } else {
    // Keep running so periodic announcements retry once a network is ready.
    OutputDebugStringA("PeerLink mDNS: IP_ADD_MEMBERSHIP failed; will retry.\n");
  }

  if (initial_ipv4 != 0) {
    in_addr mcast_if{};
    mcast_if.s_addr = initial_ipv4;
    setsockopt(sock, IPPROTO_IP, IP_MULTICAST_IF,
               reinterpret_cast<const char*>(&mcast_if), sizeof(mcast_if));
  }

  DWORD mcast_ttl = 255;
  setsockopt(sock, IPPROTO_IP, IP_MULTICAST_TTL,
             reinterpret_cast<const char*>(&mcast_ttl), sizeof(mcast_ttl));

  DWORD rcv_timeout_ms = 500;
  setsockopt(sock, SOL_SOCKET, SO_RCVTIMEO,
             reinterpret_cast<const char*>(&rcv_timeout_ms),
             sizeof(rcv_timeout_ms));

  {
    std::lock_guard<std::mutex> lock(mutex_);
    socket_ = static_cast<uintptr_t>(sock);
    multicast_joined_ = joined;
    running_.store(true);
  }

  // Send immediate initial announcement.
  SendAnnouncement(kDefaultTtlSeconds);

  listener_thread_ = std::thread(&WindowsMdnsAdvertiser::ListenerLoop, this);
  announcer_thread_ = std::thread(&WindowsMdnsAdvertiser::AnnouncerLoop, this);
  return true;
}

void WindowsMdnsAdvertiser::Stop() {
  const bool was_running = running_.exchange(false);
  if (!was_running) {
    std::lock_guard<std::mutex> lock(mutex_);
    if (wsa_initialized_) {
      WSACleanup();
      wsa_initialized_ = false;
    }
    return;
  }

  // Send RFC 6762 goodbye packet (TTL=0) before shutting down the socket.
  SendAnnouncement(0);

  // Signal stop and shut down the socket before joining threads.
  stop_cv_.notify_all();
  SOCKET sock_to_close = INVALID_SOCKET;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    if (socket_ != kInvalidSocketVal) {
      sock_to_close = static_cast<SOCKET>(socket_);
    }
  }
  if (sock_to_close != INVALID_SOCKET) {
    shutdown(sock_to_close, SD_BOTH);
  }

  if (announcer_thread_.joinable()) {
    announcer_thread_.join();
  }
  if (listener_thread_.joinable()) {
    listener_thread_.join();
  }

  {
    std::lock_guard<std::mutex> lock(mutex_);
    if (socket_ != kInvalidSocketVal) {
      sock_to_close = static_cast<SOCKET>(socket_);
      socket_ = kInvalidSocketVal;
      multicast_joined_ = false;
    } else {
      sock_to_close = INVALID_SOCKET;
    }
  }
  if (sock_to_close != INVALID_SOCKET) {
    closesocket(sock_to_close);
  }

  std::lock_guard<std::mutex> lock(mutex_);
  if (wsa_initialized_) {
    WSACleanup();
    wsa_initialized_ = false;
  }
}

void WindowsMdnsAdvertiser::SendAnnouncement(uint32_t ttl_seconds) {
  SOCKET sock = INVALID_SOCKET;
  uint32_t ipv4_nbo = 0;
  uint16_t port = 0;
  std::string instance_name;
  std::string host_name;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    if (socket_ == kInvalidSocketVal) return;
    sock = static_cast<SOCKET>(socket_);
    ipv4_nbo = local_ipv4_nbo_;
    port = service_port_;
    instance_name = instance_name_;
    host_name = host_name_;
  }

  const std::vector<uint8_t> pkt = BuildAnnouncementPacket(
      instance_name, host_name, port, ipv4_nbo, ttl_seconds);

  sockaddr_in dest{};
  dest.sin_family = AF_INET;
  dest.sin_port = htons(kMdnsPort);
  inet_pton(AF_INET, kMdnsMulticastAddr, &dest.sin_addr);

  sendto(sock, reinterpret_cast<const char*>(pkt.data()),
         static_cast<int>(pkt.size()), 0,
         reinterpret_cast<const sockaddr*>(&dest), sizeof(dest));
}

void WindowsMdnsAdvertiser::ListenerLoop() {
  const std::string target_service_lower = ToLowerAscii(kServiceType);
  std::vector<uint8_t> buf(kMaxRecvBytes);

  while (running_.load()) {
    SOCKET sock = INVALID_SOCKET;
    {
      std::lock_guard<std::mutex> lock(mutex_);
      if (socket_ == kInvalidSocketVal) break;
      sock = static_cast<SOCKET>(socket_);
    }

    sockaddr_in from{};
    int from_len = sizeof(from);
    const int received = recvfrom(
        sock, reinterpret_cast<char*>(buf.data()), static_cast<int>(buf.size()),
        0, reinterpret_cast<sockaddr*>(&from), &from_len);
    if (received <= 0) {
      continue;
    }

    if (IsPtrQueryForService(buf.data(), static_cast<size_t>(received),
                             target_service_lower)) {
      SendAnnouncement(kDefaultTtlSeconds);
    }
  }
}

void WindowsMdnsAdvertiser::AnnouncerLoop() {
  std::unique_lock<std::mutex> lock(mutex_);
  while (running_.load()) {
    if (stop_cv_.wait_for(lock,
                          std::chrono::seconds(kAnnounceIntervalSeconds),
                          [this]() { return !running_.load(); })) {
      break;
    }
    lock.unlock();
    const uint32_t resolved_ipv4 = ResolveLocalIpv4Nbo();
    {
      std::lock_guard<std::mutex> ip_lock(mutex_);
      local_ipv4_nbo_ = resolved_ipv4;
      if (resolved_ipv4 != 0 && socket_ != kInvalidSocketVal) {
        SOCKET sock = static_cast<SOCKET>(socket_);
        if (!multicast_joined_) {
          ip_mreq mreq{};
          inet_pton(AF_INET, kMdnsMulticastAddr, &mreq.imr_multiaddr);
          mreq.imr_interface.s_addr = resolved_ipv4;
          if (setsockopt(sock, IPPROTO_IP, IP_ADD_MEMBERSHIP,
                         reinterpret_cast<const char*>(&mreq),
                         sizeof(mreq)) == 0) {
            multicast_joined_ = true;
          }
        }
        in_addr mcast_if{};
        mcast_if.s_addr = resolved_ipv4;
        setsockopt(sock, IPPROTO_IP, IP_MULTICAST_IF,
                   reinterpret_cast<const char*>(&mcast_if), sizeof(mcast_if));
      }
    }
    SendAnnouncement(kDefaultTtlSeconds);
    lock.lock();
  }
}
