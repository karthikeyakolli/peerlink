#ifndef RUNNER_WINDOWS_MDNS_ADVERTISER_H_
#define RUNNER_WINDOWS_MDNS_ADVERTISER_H_

#include <atomic>
#include <condition_variable>
#include <cstdint>
#include <mutex>
#include <string>
#include <thread>

// Native Win32/Winsock2 RFC 6762 mDNS advertiser & responder for
// `_peerlink._tcp.local.`.
// Deliberately keeps <winsock2.h> and <windows.h> out of this header to avoid
// macro and winsock.h redefinition conflicts with Flutter runner headers.
class WindowsMdnsAdvertiser {
 public:
  static constexpr uint16_t kDefaultPort = 8765;
  static constexpr uint16_t kMdnsPort = 5353;
  static constexpr uint32_t kDefaultTtlSeconds = 120;
  static constexpr int kAnnounceIntervalSeconds = 15;

  WindowsMdnsAdvertiser();
  ~WindowsMdnsAdvertiser();

  WindowsMdnsAdvertiser(const WindowsMdnsAdvertiser&) = delete;
  WindowsMdnsAdvertiser& operator=(const WindowsMdnsAdvertiser&) = delete;

  // Starts advertising `_peerlink._tcp.local.` on UDP multicast 224.0.0.251:5353.
  // If |instance_name| is empty, the local hostname is used.
  bool Start(uint16_t service_port = kDefaultPort,
             const std::string& instance_name = {});

  // Sends an RFC 6762 goodbye packet (TTL=0), stops background threads, and
  // closes the multicast socket.
  void Stop();

  bool IsRunning() const;

 private:
  void ListenerLoop();
  void AnnouncerLoop();
  void SendAnnouncement(uint32_t ttl_seconds);

  uintptr_t socket_;
  bool wsa_initialized_ = false;
  std::atomic<bool> running_{false};

  std::mutex mutex_;
  std::condition_variable stop_cv_;
  std::thread listener_thread_;
  std::thread announcer_thread_;

  uint16_t service_port_ = kDefaultPort;
  std::string instance_name_;
  std::string host_name_;
  uint32_t local_ipv4_nbo_ = 0;
  bool multicast_joined_ = false;
};

#endif  // RUNNER_WINDOWS_MDNS_ADVERTISER_H_
