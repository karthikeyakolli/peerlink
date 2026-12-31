#include "windows_hyperbeam_engine.h"
#include "windows_hyperbeam_crypto.h"

#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <winsock2.h>
#include <ws2tcpip.h>
#include <windows.h>
#include <bcrypt.h>

#include <algorithm>
#include <cctype>
#include <climits>
#include <cstring>
#include <thread>
#include <utility>

namespace {

constexpr uint64_t kFourMb = 4ULL * 1024ULL * 1024ULL;
constexpr uint64_t kFiveHundredMb = 500ULL * 1024ULL * 1024ULL;
constexpr uint32_t kMaxFileNameBytes = 1024;
constexpr size_t kSha256HexLength = 64;
constexpr size_t kMaxParallelSendStreams = 4;
constexpr DWORD kHashIoBufferBytes = 64 * 1024;
constexpr DWORD kSocketTimeoutMs = 30000;

bool EqualsIgnoreCase(const std::string& a, const std::string& b) {
  if (a.size() != b.size()) return false;
  for (size_t i = 0; i < a.size(); ++i) {
    if (std::tolower(static_cast<unsigned char>(a[i])) !=
        std::tolower(static_cast<unsigned char>(b[i]))) {
      return false;
    }
  }
  return true;
}

std::string ComputeSha256Hex(const std::wstring& path) {
  HANDLE file = CreateFileW(path.c_str(), GENERIC_READ, FILE_SHARE_READ,
                            nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL,
                            nullptr);
  if (file == INVALID_HANDLE_VALUE) {
    return {};
  }

  BCRYPT_ALG_HANDLE alg = nullptr;
  BCRYPT_HASH_HANDLE hash = nullptr;
  std::string hex_result;

  do {
    if (BCryptOpenAlgorithmProvider(&alg, BCRYPT_SHA256_ALGORITHM, nullptr,
                                    0) != 0) {
      break;
    }

    DWORD obj_len = 0;
    DWORD cb_data = 0;
    if (BCryptGetProperty(alg, BCRYPT_OBJECT_LENGTH,
                          reinterpret_cast<PUCHAR>(&obj_len), sizeof(obj_len),
                          &cb_data, 0) != 0 ||
        obj_len == 0) {
      break;
    }

    DWORD hash_len = 0;
    if (BCryptGetProperty(alg, BCRYPT_HASH_LENGTH,
                          reinterpret_cast<PUCHAR>(&hash_len), sizeof(hash_len),
                          &cb_data, 0) != 0 ||
        hash_len == 0) {
      break;
    }

    std::vector<UCHAR> hash_obj(obj_len);
    std::vector<UCHAR> digest(hash_len);
    if (BCryptCreateHash(alg, &hash, hash_obj.data(), obj_len, nullptr, 0,
                         0) != 0) {
      break;
    }

    std::vector<UCHAR> buf(kHashIoBufferBytes);
    bool read_ok = true;
    while (true) {
      DWORD bytes_read = 0;
      if (!ReadFile(file, buf.data(), static_cast<DWORD>(buf.size()),
                    &bytes_read, nullptr)) {
        read_ok = false;
        break;
      }
      if (bytes_read == 0) break;
      if (BCryptHashData(hash, buf.data(), bytes_read, 0) != 0) {
        read_ok = false;
        break;
      }
    }
    if (!read_ok) break;

    if (BCryptFinishHash(hash, digest.data(), hash_len, 0) != 0) {
      break;
    }

    static const char kHexDigits[] = "0123456789abcdef";
    hex_result.reserve(hash_len * 2);
    for (UCHAR byte : digest) {
      hex_result.push_back(kHexDigits[(byte >> 4) & 0x0F]);
      hex_result.push_back(kHexDigits[byte & 0x0F]);
    }
  } while (false);

  if (hash) BCryptDestroyHash(hash);
  if (alg) BCryptCloseAlgorithmProvider(alg, 0);
  CloseHandle(file);
  return hex_result;
}

void WriteBe32(std::vector<uint8_t>& out, uint32_t val) {
  out.push_back(static_cast<uint8_t>((val >> 24) & 0xFF));
  out.push_back(static_cast<uint8_t>((val >> 16) & 0xFF));
  out.push_back(static_cast<uint8_t>((val >> 8) & 0xFF));
  out.push_back(static_cast<uint8_t>(val & 0xFF));
}

void WriteBe64(std::vector<uint8_t>& out, uint64_t val) {
  for (int shift = 56; shift >= 0; shift -= 8) {
    out.push_back(static_cast<uint8_t>((val >> shift) & 0xFF));
  }
}

uint32_t ReadBe32(const uint8_t* p) {
  return (static_cast<uint32_t>(p[0]) << 24) |
         (static_cast<uint32_t>(p[1]) << 16) |
         (static_cast<uint32_t>(p[2]) << 8) |
         static_cast<uint32_t>(p[3]);
}

uint64_t ReadBe64(const uint8_t* p) {
  uint64_t val = 0;
  for (int i = 0; i < 8; ++i) {
    val = (val << 8) | static_cast<uint64_t>(p[i]);
  }
  return val;
}

bool IsValidFrameType(uint8_t code) {
  return code >= 0x01 && code <= 0x09;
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

void TuneHyperBeamSocket(SOCKET sock) {
  int buf_size = WindowsHyperBeamEngine::kSocketBufferBytes;
  setsockopt(sock, SOL_SOCKET, SO_SNDBUF,
             reinterpret_cast<const char*>(&buf_size), sizeof(buf_size));
  setsockopt(sock, SOL_SOCKET, SO_RCVBUF,
             reinterpret_cast<const char*>(&buf_size), sizeof(buf_size));
  int nodelay = 1;
  setsockopt(sock, IPPROTO_TCP, TCP_NODELAY,
             reinterpret_cast<const char*>(&nodelay), sizeof(nodelay));
  DWORD timeout_ms = kSocketTimeoutMs;
  setsockopt(sock, SOL_SOCKET, SO_RCVTIMEO,
             reinterpret_cast<const char*>(&timeout_ms), sizeof(timeout_ms));
  setsockopt(sock, SOL_SOCKET, SO_SNDTIMEO,
             reinterpret_cast<const char*>(&timeout_ms), sizeof(timeout_ms));
}

SOCKET ConnectHyperBeamSocket(const std::string& host, int port) {
  addrinfo hints{};
  hints.ai_family = AF_UNSPEC;
  hints.ai_socktype = SOCK_STREAM;
  hints.ai_protocol = IPPROTO_TCP;
  std::string port_str = std::to_string(port);
  addrinfo* result = nullptr;
  int rc = getaddrinfo(host.c_str(), port_str.c_str(), &hints, &result);
  if (rc != 0 || !result) {
    return INVALID_SOCKET;
  }

  SOCKET sock = INVALID_SOCKET;
  for (addrinfo* p = result; p != nullptr; p = p->ai_next) {
    sock = socket(p->ai_family, p->ai_socktype, p->ai_protocol);
    if (sock == INVALID_SOCKET) continue;
    TuneHyperBeamSocket(sock);
    if (connect(sock, p->ai_addr, static_cast<int>(p->ai_addrlen)) == 0) {
      break;
    }
    closesocket(sock);
    sock = INVALID_SOCKET;
  }
  freeaddrinfo(result);
  return sock;
}

bool SendAll(SOCKET sock, const uint8_t* data, size_t len) {
  size_t sent_total = 0;
  while (sent_total < len) {
    size_t remaining = len - sent_total;
    int chunk = static_cast<int>(
        std::min<size_t>(remaining, static_cast<size_t>(1024 * 1024)));
    int n = send(sock, reinterpret_cast<const char*>(data + sent_total), chunk, 0);
    if (n <= 0) {
      return false;
    }
    sent_total += static_cast<size_t>(n);
  }
  return true;
}

bool RecvAll(SOCKET sock, uint8_t* data, size_t len) {
  size_t recv_total = 0;
  while (recv_total < len) {
    size_t remaining = len - recv_total;
    int chunk = static_cast<int>(
        std::min<size_t>(remaining, static_cast<size_t>(1024 * 1024)));
    int n = recv(sock, reinterpret_cast<char*>(data + recv_total), chunk, 0);
    if (n <= 0) {
      return false;
    }
    recv_total += static_cast<size_t>(n);
  }
  return true;
}

bool SendFrame(SOCKET sock, const WindowsHyperBeamEngine::Frame& frame) {
  std::vector<uint8_t> encoded = WindowsHyperBeamEngine::EncodeFrame(frame);
  if (encoded.empty()) return false;
  return SendAll(sock, encoded.data(), encoded.size());
}

bool RecvFrame(SOCKET sock, WindowsHyperBeamEngine::Frame* out_frame) {
  uint8_t header[WindowsHyperBeamEngine::kHeaderSize]{};
  if (!RecvAll(sock, header, sizeof(header))) {
    return false;
  }
  WindowsHyperBeamEngine::FrameType type{};
  uint32_t payload_len = 0;
  uint64_t nonce = 0;
  if (!WindowsHyperBeamEngine::DecodeHeader(header, &type, &payload_len, &nonce)) {
    return false;
  }
  if (payload_len > WindowsHyperBeamEngine::kMaxPayloadBytes) {
    return false;
  }
  out_frame->type = type;
  out_frame->nonce = nonce;
  out_frame->payload.resize(payload_len);
  if (payload_len > 0) {
    if (!RecvAll(sock, out_frame->payload.data(), payload_len)) {
      return false;
    }
  }
  return true;
}

bool IsReservedDeviceName(const std::string& name) {
  std::string base = name;
  size_t dot = base.find('.');
  if (dot != std::string::npos) {
    base = base.substr(0, dot);
  }
  for (char& ch : base) {
    ch = static_cast<char>(std::toupper(static_cast<unsigned char>(ch)));
  }
  static const char* const kReserved[] = {
      "CON", "PRN", "AUX", "NUL",
      "COM1", "COM2", "COM3", "COM4", "COM5", "COM6", "COM7", "COM8", "COM9",
      "LPT1", "LPT2", "LPT3", "LPT4", "LPT5", "LPT6", "LPT7", "LPT8", "LPT9"};
  for (const char* r : kReserved) {
    if (base == r) return true;
  }
  return false;
}

size_t BitmaskByteCount(uint32_t total_chunks) {
  return (static_cast<size_t>(total_chunks) + 7U) >> 3U;
}

bool IsBitSet(const std::vector<uint8_t>& mask, uint32_t index) {
  size_t byte_idx = static_cast<size_t>(index) >> 3U;
  if (byte_idx >= mask.size()) return false;
  return (mask[byte_idx] & static_cast<uint8_t>(1U << (index & 7U))) != 0;
}

void SetBit(std::vector<uint8_t>& mask, uint32_t index) {
  size_t byte_idx = static_cast<size_t>(index) >> 3U;
  if (byte_idx >= mask.size()) return;
  mask[byte_idx] |= static_cast<uint8_t>(1U << (index & 7U));
}

bool AreAllBitsSet(const std::vector<uint8_t>& mask, uint32_t total_chunks) {
  for (uint32_t i = 0; i < total_chunks; ++i) {
    if (!IsBitSet(mask, i)) return false;
  }
  return true;
}

void LoadResumeMask(const std::wstring& resume_path,
                    uint32_t total_chunks,
                    std::vector<uint8_t>* out_mask) {
  size_t required = BitmaskByteCount(total_chunks);
  out_mask->assign(required, 0);
  if (required == 0) return;

  HANDLE h = CreateFileW(resume_path.c_str(), GENERIC_READ, FILE_SHARE_READ,
                         nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
  if (h == INVALID_HANDLE_VALUE) return;

  DWORD bytes_read = 0;
  std::vector<uint8_t> buf(required, 0);
  if (ReadFile(h, buf.data(), static_cast<DWORD>(required), &bytes_read, nullptr) &&
      bytes_read == static_cast<DWORD>(required)) {
    uint32_t rem = total_chunks & 7U;
    if (rem != 0) {
      buf[required - 1] &= static_cast<uint8_t>((1U << rem) - 1U);
    }
    *out_mask = std::move(buf);
  }
  CloseHandle(h);
}

bool SaveResumeMask(const std::wstring& resume_path,
                    const std::vector<uint8_t>& mask) {
  const std::wstring tmp_path = resume_path + L".tmp";
  HANDLE h = CreateFileW(tmp_path.c_str(), GENERIC_WRITE, 0, nullptr,
                         CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
  if (h == INVALID_HANDLE_VALUE) return false;
  DWORD written = 0;
  BOOL ok = TRUE;
  if (!mask.empty()) {
    ok = WriteFile(h, mask.data(), static_cast<DWORD>(mask.size()), &written, nullptr) &&
         written == static_cast<DWORD>(mask.size());
  }
  if (ok) {
    FlushFileBuffers(h);
  }
  CloseHandle(h);
  if (!ok) {
    DeleteFileW(tmp_path.c_str());
    return false;
  }
  if (!MoveFileExW(tmp_path.c_str(), resume_path.c_str(),
                   MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH)) {
    DeleteFileW(tmp_path.c_str());
    return false;
  }
  return true;
}

std::wstring JoinPath(const std::wstring& dir, const std::wstring& name) {
  if (dir.empty()) return name;
  wchar_t last = dir.back();
  if (last == L'\\' || last == L'/') {
    return dir + name;
  }
  return dir + L"\\" + name;
}

std::string ExtractBaseName(const std::string& path) {
  size_t pos = path.find_last_of("/\\");
  if (pos == std::string::npos) return path;
  return path.substr(pos + 1);
}

bool IsReparsePointPath(const std::wstring& path) {
  DWORD attrs = GetFileAttributesW(path.c_str());
  return attrs != INVALID_FILE_ATTRIBUTES &&
         (attrs & FILE_ATTRIBUTE_REPARSE_POINT) != 0;
}

bool EnsureDirectoryExists(const std::wstring& dir) {
  if (dir.empty()) return false;
  DWORD attrs = GetFileAttributesW(dir.c_str());
  if (attrs != INVALID_FILE_ATTRIBUTES) {
    return (attrs & FILE_ATTRIBUTE_DIRECTORY) != 0 &&
           (attrs & FILE_ATTRIBUTE_REPARSE_POINT) == 0;
  }
  if (CreateDirectoryW(dir.c_str(), nullptr)) {
    return true;
  }
  return GetLastError() == ERROR_ALREADY_EXISTS;
}

bool HasSufficientDiskSpace(const std::wstring& dir, uint64_t required_bytes) {
  ULARGE_INTEGER free_bytes_available{};
  if (!GetDiskFreeSpaceExW(dir.c_str(), &free_bytes_available, nullptr,
                           nullptr)) {
    return true;
  }
  return free_bytes_available.QuadPart >= required_bytes;
}

std::string FormatWsaError(const char* prefix, int code) {
  return std::string(prefix) + " (WSA error " + std::to_string(code) + ")";
}

std::string GetPeerIpString(SOCKET sock) {
  sockaddr_storage addr{};
  int len = sizeof(addr);
  if (getpeername(sock, reinterpret_cast<sockaddr*>(&addr), &len) != 0) {
    return {};
  }
  char buf[INET6_ADDRSTRLEN]{};
  if (addr.ss_family == AF_INET) {
    auto* sin = reinterpret_cast<sockaddr_in*>(&addr);
    if (inet_ntop(AF_INET, &sin->sin_addr, buf, sizeof(buf))) {
      return std::string(buf);
    }
  } else if (addr.ss_family == AF_INET6) {
    auto* sin6 = reinterpret_cast<sockaddr_in6*>(&addr);
    if (IN6_IS_ADDR_V4MAPPED(&sin6->sin6_addr)) {
      in_addr v4{};
      std::memcpy(&v4, &sin6->sin6_addr.s6_addr[12], sizeof(v4));
      if (inet_ntop(AF_INET, &v4, buf, sizeof(buf))) {
        return std::string(buf);
      }
    }
    if (inet_ntop(AF_INET6, &sin6->sin6_addr, buf, sizeof(buf))) {
      return std::string(buf);
    }
  }
  return {};
}

}  // namespace

struct WindowsHyperBeamEngine::TransferSession {
  std::mutex mutex;
  std::wstring part_path;
  std::wstring resume_path;
  std::wstring final_path;
  HANDLE part_handle = INVALID_HANDLE_VALUE;
  uint64_t file_size = 0;
  uint32_t chunk_size = 0;
  uint32_t total_chunks = 0;
  std::string expected_sha256_hex;
  std::string owner_ip;
  std::vector<uint8_t> resume_mask;
  bool closed = false;

  ~TransferSession() { CloseLocked(); }

  void CloseLocked() {
    if (part_handle != INVALID_HANDLE_VALUE) {
      FlushFileBuffers(part_handle);
      CloseHandle(part_handle);
      part_handle = INVALID_HANDLE_VALUE;
    }
    closed = true;
  }

  void Close() {
    std::lock_guard<std::mutex> lock(mutex);
    CloseLocked();
  }

  std::vector<uint8_t> GetBitmaskCopy() {
    std::lock_guard<std::mutex> lock(mutex);
    return resume_mask;
  }

  bool WriteChunk(uint32_t chunk_index,
                  const uint8_t* data,
                  size_t len,
                  std::string* out_error) {
    std::lock_guard<std::mutex> lock(mutex);
    if (closed || part_handle == INVALID_HANDLE_VALUE) {
      if (out_error) *out_error = "Transfer session is closed";
      return false;
    }
    if (chunk_index >= total_chunks) {
      if (out_error) *out_error = "Out-of-range chunkIndex in CHUNK_DATA";
      return false;
    }
    uint64_t offset = static_cast<uint64_t>(chunk_index) * chunk_size;
    if (offset > file_size) {
      if (out_error) *out_error = "CHUNK_DATA offset exceeds declared fileSize";
      return false;
    }
    uint64_t expected_len =
        std::min<uint64_t>(chunk_size, file_size - offset);
    if (static_cast<uint64_t>(len) != expected_len) {
      if (out_error) {
        *out_error = "CHUNK_DATA length does not match expected chunk size";
      }
      return false;
    }
    LARGE_INTEGER li{};
    li.QuadPart = static_cast<LONGLONG>(offset);
    if (!SetFilePointerEx(part_handle, li, nullptr, FILE_BEGIN)) {
      if (out_error) *out_error = "Failed to seek in .part file";
      return false;
    }
    DWORD written = 0;
    if (len > 0 &&
        (!WriteFile(part_handle, data, static_cast<DWORD>(len), &written,
                    nullptr) ||
         written != static_cast<DWORD>(len))) {
      if (out_error) *out_error = "Failed to write chunk to .part file";
      return false;
    }
    SetBit(resume_mask, chunk_index);
    SaveResumeMask(resume_path, resume_mask);
    return true;
  }

  bool VerifyAndCommit(std::string* out_error) {
    std::lock_guard<std::mutex> lock(mutex);
    if (closed || part_handle == INVALID_HANDLE_VALUE) {
      if (out_error) *out_error = "Transfer session is closed";
      return false;
    }
    if (!AreAllBitsSet(resume_mask, total_chunks)) {
      if (out_error) {
        *out_error = "COMPLETE received before all chunks were acknowledged";
      }
      return false;
    }

    LARGE_INTEGER end_li{};
    end_li.QuadPart = static_cast<LONGLONG>(file_size);
    if (!SetFilePointerEx(part_handle, end_li, nullptr, FILE_BEGIN)) {
      if (out_error) *out_error = "Failed to seek to declared file size";
      return false;
    }
    if (!SetEndOfFile(part_handle)) {
      if (out_error) *out_error = "Failed to truncate .part file";
      return false;
    }
    CloseLocked();

    if (expected_sha256_hex.size() != kSha256HexLength) {
      if (out_error) *out_error = "Missing or invalid expected SHA-256 digest";
      return false;
    }
    std::string actual_sha256 = ComputeSha256Hex(part_path);
    if (actual_sha256.empty() ||
        !EqualsIgnoreCase(actual_sha256, expected_sha256_hex)) {
      if (out_error) *out_error = "SHA-256 verification failed";
      return false;
    }

    if (IsReparsePointPath(part_path) || IsReparsePointPath(final_path) ||
        IsReparsePointPath(resume_path)) {
      if (out_error) *out_error = "Rejected reparse point during commit";
      return false;
    }

    // Atomic rename .part -> final file; never auto-execute received files.
    if (!MoveFileExW(part_path.c_str(), final_path.c_str(),
                     MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH)) {
      if (out_error) *out_error = "Failed to atomically finalize received file";
      return false;
    }
    DeleteFileW(resume_path.c_str());
    return true;
  }
};

struct WindowsHyperBeamEngine::RuntimeState {
  struct TrackedThread {
    std::thread thread;
    std::shared_ptr<std::atomic<bool>> done;
  };
  std::thread accept_thread;
  std::vector<TrackedThread> worker_threads;
  std::vector<uintptr_t> active_sockets;

  void ReapFinishedLocked() {
    auto it = worker_threads.begin();
    while (it != worker_threads.end()) {
      if (it->done && it->done->load()) {
        if (it->thread.joinable()) it->thread.join();
        it = worker_threads.erase(it);
      } else {
        ++it;
      }
    }
  }
};

WindowsHyperBeamEngine::WindowsHyperBeamEngine()
    : runtime_(std::make_unique<RuntimeState>()),
      crypto_self_test_ok_(hyperbeam_crypto::SelfTest()) {}

WindowsHyperBeamEngine::~WindowsHyperBeamEngine() {
  Dispose();
}

std::vector<uint8_t> WindowsHyperBeamEngine::EncodeFrame(const Frame& frame) {
  if (frame.payload.size() > kMaxPayloadBytes) {
    return {};
  }
  std::vector<uint8_t> out;
  out.reserve(kHeaderSize + frame.payload.size());
  out.push_back(kMagic0);
  out.push_back(kMagic1);
  out.push_back(kVersion);
  out.push_back(static_cast<uint8_t>(frame.type));
  WriteBe32(out, static_cast<uint32_t>(frame.payload.size()));
  WriteBe64(out, frame.nonce);
  out.insert(out.end(), frame.payload.begin(), frame.payload.end());
  return out;
}

bool WindowsHyperBeamEngine::DecodeHeader(const uint8_t header[kHeaderSize],
                                          FrameType* out_type,
                                          uint32_t* out_payload_len,
                                          uint64_t* out_nonce) {
  if (!header || !out_type || !out_payload_len || !out_nonce) {
    return false;
  }
  if (header[0] != kMagic0 || header[1] != kMagic1) {
    return false;
  }
  if (header[2] != kVersion) {
    return false;
  }
  if (!IsValidFrameType(header[3])) {
    return false;
  }
  uint32_t payload_len = ReadBe32(header + 4);
  if (payload_len > kMaxPayloadBytes) {
    return false;
  }
  *out_type = static_cast<FrameType>(header[3]);
  *out_payload_len = payload_len;
  *out_nonce = ReadBe64(header + 8);
  return true;
}

uint32_t WindowsHyperBeamEngine::AdaptiveChunkSize(uint64_t file_size_bytes) {
  if (file_size_bytes < kFourMb) return kChunk256Kb;
  if (file_size_bytes <= kFiveHundredMb) return kChunk2Mb;
  return kChunk4Mb;
}

bool WindowsHyperBeamEngine::SanitizeFilename(const std::string& raw_name,
                                              std::string* out_safe_name) {
  if (!out_safe_name || raw_name.empty()) return false;
  // Reject embedded null bytes, drive colons, and traversal markers.
  if (raw_name.find('\0') != std::string::npos) return false;
  if (raw_name.find(':') != std::string::npos) return false;
  if (raw_name.find("..") != std::string::npos) return false;

  // Strip any directory prefix by taking only the substring after the last separator.
  size_t last_sep = raw_name.find_last_of("/\\");
  std::string name =
      (last_sep == std::string::npos) ? raw_name : raw_name.substr(last_sep + 1);

  // Trim trailing spaces/dots (Windows forbids trailing dots/spaces).
  while (!name.empty() && (name.back() == ' ' || name.back() == '.')) {
    name.pop_back();
  }
  if (name.empty() || name == "." || name == "..") return false;

  // Reject control characters and forbidden Windows filename characters.
  for (unsigned char ch : name) {
    if (ch < 0x20 || ch == 0x7F || ch == '<' || ch == '>' || ch == '"' ||
        ch == '|' || ch == '?' || ch == '*') {
      return false;
    }
  }
  if (IsReservedDeviceName(name)) return false;

  *out_safe_name = std::move(name);
  return true;
}

bool WindowsHyperBeamEngine::EnsureWsaInitialized() {
  std::lock_guard<std::mutex> lock(state_mutex_);
  if (wsa_initialized_) return true;
  WSADATA wsa_data{};
  int rc = WSAStartup(MAKEWORD(2, 2), &wsa_data);
  if (rc != 0) {
    last_error_ = FormatWsaError("WSAStartup failed", rc);
    return false;
  }
  wsa_initialized_ = true;
  return true;
}

void WindowsHyperBeamEngine::SetLastError(const std::string& error) {
  std::lock_guard<std::mutex> lock(state_mutex_);
  last_error_ = error;
}

void WindowsHyperBeamEngine::RegisterActiveSocket(uintptr_t sock) {
  if (sock == static_cast<uintptr_t>(INVALID_SOCKET)) return;
  std::lock_guard<std::mutex> lock(state_mutex_);
  runtime_->active_sockets.push_back(sock);
}

void WindowsHyperBeamEngine::CloseActiveSocket(uintptr_t sock) {
  if (sock == static_cast<uintptr_t>(INVALID_SOCKET)) return;
  bool should_close = false;
  {
    std::lock_guard<std::mutex> lock(state_mutex_);
    auto& sockets = runtime_->active_sockets;
    auto it = std::find(sockets.begin(), sockets.end(), sock);
    if (it != sockets.end()) {
      sockets.erase(it);
      should_close = true;
    }
  }
  if (should_close) {
    SOCKET s = static_cast<SOCKET>(sock);
    shutdown(s, SD_BOTH);
    closesocket(s);
  }
}

bool WindowsHyperBeamEngine::StartServer(int port, const std::string& save_dir) {
  std::lock_guard<std::mutex> lifecycle_lock(lifecycle_mutex_);
  if (disposed_.load()) return false;
  if (port <= 0 || port > 65535) {
    SetLastError("Invalid port: " + std::to_string(port));
    return false;
  }
  if (save_dir.empty()) {
    SetLastError("saveDir must not be empty");
    return false;
  }
  std::wstring wide_save_dir = Utf8ToWide(save_dir);
  if (!EnsureDirectoryExists(wide_save_dir)) {
    SetLastError("Failed to create or access saveDir: " + save_dir);
    return false;
  }
  if (!EnsureWsaInitialized()) {
    return false;
  }

  StopServerLocked();

  SOCKET sock = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
  if (sock == INVALID_SOCKET) {
    SetLastError(FormatWsaError("Failed to create listen socket", WSAGetLastError()));
    return false;
  }

  BOOL exclusive = TRUE;
  setsockopt(sock, SOL_SOCKET, SO_EXCLUSIVEADDRUSE,
             reinterpret_cast<const char*>(&exclusive), sizeof(exclusive));
  TuneHyperBeamSocket(sock);

  sockaddr_in addr{};
  addr.sin_family = AF_INET;
  addr.sin_addr.s_addr = htonl(INADDR_ANY);
  addr.sin_port = htons(static_cast<u_short>(port));

  if (bind(sock, reinterpret_cast<sockaddr*>(&addr), sizeof(addr)) == SOCKET_ERROR) {
    int err = WSAGetLastError();
    closesocket(sock);
    SetLastError(FormatWsaError("Failed to bind HyperBeam server", err));
    return false;
  }

  if (listen(sock, SOMAXCONN) == SOCKET_ERROR) {
    int err = WSAGetLastError();
    closesocket(sock);
    SetLastError(FormatWsaError("Failed to listen on HyperBeam socket", err));
    return false;
  }

  {
    std::lock_guard<std::mutex> lock(state_mutex_);
    listen_socket_ = static_cast<uintptr_t>(sock);
    server_running_ = true;
    server_port_ = port;
    save_dir_ = save_dir;
    last_error_.clear();
    runtime_->accept_thread = std::thread(
        [this, sock_ptr = static_cast<uintptr_t>(sock), save_dir]() {
          AcceptLoop(sock_ptr, save_dir);
        });
  }

  return true;
}

void WindowsHyperBeamEngine::ClearActiveSession() {
  std::shared_ptr<TransferSession> previous;
  {
    std::lock_guard<std::mutex> lock(state_mutex_);
    previous = std::move(active_session_);
  }
  if (previous) {
    previous->Close();
  }
}

void WindowsHyperBeamEngine::StopServer() {
  std::lock_guard<std::mutex> lifecycle_lock(lifecycle_mutex_);
  StopServerLocked();
}

void WindowsHyperBeamEngine::StopServerLocked() {
  SOCKET sock_to_close = INVALID_SOCKET;
  std::shared_ptr<TransferSession> previous_session;
  std::thread accept_to_join;
  {
    std::lock_guard<std::mutex> lock(state_mutex_);
    if (listen_socket_ != static_cast<uintptr_t>(~0ULL)) {
      sock_to_close = static_cast<SOCKET>(listen_socket_);
      listen_socket_ = static_cast<uintptr_t>(~0ULL);
    }
    previous_session = std::move(active_session_);
    server_running_ = false;
    if (runtime_->accept_thread.joinable()) {
      accept_to_join = std::move(runtime_->accept_thread);
    }
  }
  if (sock_to_close != INVALID_SOCKET) {
    shutdown(sock_to_close, SD_BOTH);
    closesocket(sock_to_close);
  }
  if (accept_to_join.joinable() &&
      accept_to_join.get_id() != std::this_thread::get_id()) {
    accept_to_join.join();
  }
  if (previous_session) {
    previous_session->Close();
  }
}

void WindowsHyperBeamEngine::AcceptLoop(uintptr_t listen_sock, std::string save_dir) {
  SOCKET server_sock = static_cast<SOCKET>(listen_sock);
  while (!disposed_.load()) {
    sockaddr_in client_addr{};
    int client_len = sizeof(client_addr);
    SOCKET client_sock =
        accept(server_sock, reinterpret_cast<sockaddr*>(&client_addr), &client_len);
    if (client_sock == INVALID_SOCKET) {
      break;
    }
    TuneHyperBeamSocket(client_sock);
    uintptr_t c = static_cast<uintptr_t>(client_sock);
    auto done = std::make_shared<std::atomic<bool>>(false);
    std::lock_guard<std::mutex> lock(state_mutex_);
    if (disposed_.load()) {
      shutdown(client_sock, SD_BOTH);
      closesocket(client_sock);
      break;
    }
    runtime_->ReapFinishedLocked();
    if (runtime_->worker_threads.size() >= kMaxWorkerThreads) {
      shutdown(client_sock, SD_BOTH);
      closesocket(client_sock);
      continue;
    }
    runtime_->active_sockets.push_back(c);
    runtime_->worker_threads.push_back(RuntimeState::TrackedThread{
        std::thread([this, c, save_dir, done]() {
          HandleClient(c, save_dir);
          done->store(true);
        }),
        done});
  }

  std::lock_guard<std::mutex> lock(state_mutex_);
  if (listen_socket_ == listen_sock) {
    listen_socket_ = static_cast<uintptr_t>(~0ULL);
    server_running_ = false;
  }
}

void WindowsHyperBeamEngine::HandleClient(uintptr_t client_sock, std::string save_dir) {
  SOCKET sock = static_cast<SOCKET>(client_sock);
  active_transfers_.fetch_add(1);

  const std::string client_ip = GetPeerIpString(sock);
  const auto is_owner = [&client_ip](const std::shared_ptr<TransferSession>& s) -> bool {
    return s && !client_ip.empty() && !s->owner_ip.empty() &&
           s->owner_ip == client_ip;
  };

  std::wstring wide_save_dir = Utf8ToWide(save_dir);
  uint64_t tx_nonce = 1;

  while (!disposed_.load()) {
    Frame frame;
    if (!RecvFrame(sock, &frame)) {
      break;
    }

    if (frame.type == FrameType::kHello) {
      Frame reply{FrameType::kHello, frame.nonce, {}};
      SendFrame(sock, reply);
      continue;
    }

    if (frame.type == FrameType::kLinkProbe) {
      Frame reply{FrameType::kLinkProbe, frame.nonce, frame.payload};
      SendFrame(sock, reply);
      continue;
    }

    if (frame.type == FrameType::kManifest) {
      const uint8_t* p = frame.payload.data();
      size_t rem = frame.payload.size();
      if (rem < 4) {
        SetLastError("Malformed MANIFEST frame");
        break;
      }
      uint32_t name_len = ReadBe32(p);
      p += 4;
      rem -= 4;
      if (name_len == 0 || name_len > kMaxFileNameBytes || name_len > rem) {
        SetLastError("MANIFEST filename length mismatch");
        break;
      }
      std::string raw_name(reinterpret_cast<const char*>(p), name_len);
      p += name_len;
      rem -= name_len;

      if (rem < 8 + 4 + 4 + 4) {
        SetLastError("Truncated MANIFEST payload");
        break;
      }
      uint64_t file_size = ReadBe64(p);
      uint32_t chunk_size = ReadBe32(p + 8);
      uint32_t total_chunks = ReadBe32(p + 12);
      uint32_t sha_len = ReadBe32(p + 16);
      p += 20;
      rem -= 20;
      if (sha_len != kSha256HexLength || sha_len > rem) {
        SetLastError("MANIFEST requires a 64-character SHA-256 hex digest");
        break;
      }
      std::string sha256_hex(reinterpret_cast<const char*>(p), sha_len);

      if (file_size > static_cast<uint64_t>(INT64_MAX)) {
        SetLastError("MANIFEST fileSize exceeds supported maximum");
        break;
      }
      if (chunk_size == 0 || chunk_size > kMaxPayloadBytes - 4) {
        SetLastError("Invalid chunkSize in MANIFEST");
        break;
      }
      uint64_t expected_chunks =
          file_size == 0 ? 0 : (((file_size - 1) / chunk_size) + 1);
      if (expected_chunks != total_chunks) {
        SetLastError("MANIFEST totalChunks mismatch");
        break;
      }

      std::string safe_name;
      if (!SanitizeFilename(raw_name, &safe_name)) {
        SetLastError("Rejected unsafe filename in MANIFEST");
        Frame cancel{FrameType::kCancelFile, tx_nonce++, {}};
        SendFrame(sock, cancel);
        break;
      }

      if (!HasSufficientDiskSpace(wide_save_dir, file_size)) {
        SetLastError("Insufficient storage space on receiver");
        const std::string reason = "Insufficient storage space";
        std::vector<uint8_t> cancel_payload(reason.begin(), reason.end());
        Frame cancel{FrameType::kCancelFile, tx_nonce++,
                     std::move(cancel_payload)};
        SendFrame(sock, cancel);
        break;
      }

      auto session = std::make_shared<TransferSession>();
      std::wstring wide_name = Utf8ToWide(safe_name);
      session->final_path = JoinPath(wide_save_dir, wide_name);
      session->part_path = session->final_path + L".part";
      session->resume_path = session->final_path + L".resume";
      session->file_size = file_size;
      session->chunk_size = chunk_size;
      session->total_chunks = total_chunks;
      session->expected_sha256_hex = std::move(sha256_hex);
      session->owner_ip = client_ip;

      if (IsReparsePointPath(wide_save_dir) ||
          IsReparsePointPath(session->final_path) ||
          IsReparsePointPath(session->part_path) ||
          IsReparsePointPath(session->resume_path)) {
        SetLastError("Rejected reparse point destination path");
        const std::string reason = "Rejected unsafe path";
        std::vector<uint8_t> cancel_payload(reason.begin(), reason.end());
        Frame cancel{FrameType::kCancelFile, tx_nonce++,
                     std::move(cancel_payload)};
        SendFrame(sock, cancel);
        break;
      }

      {
        std::lock_guard<std::mutex> lock(state_mutex_);
        if (active_session_) {
          SetLastError("Rejected concurrent MANIFEST: server busy");
          const std::string reason = "Server busy";
          std::vector<uint8_t> cancel_payload(reason.begin(), reason.end());
          Frame cancel{FrameType::kCancelFile, tx_nonce++,
                       std::move(cancel_payload)};
          SendFrame(sock, cancel);
          break;
        }
        active_session_ = session;
      }

      DWORD part_attrs = GetFileAttributesW(session->part_path.c_str());
      if (part_attrs != INVALID_FILE_ATTRIBUTES &&
          (part_attrs & FILE_ATTRIBUTE_DIRECTORY) == 0) {
        LoadResumeMask(session->resume_path, total_chunks,
                       &session->resume_mask);
      } else {
        session->resume_mask.assign(BitmaskByteCount(total_chunks), 0);
        DeleteFileW(session->resume_path.c_str());
      }

      session->part_handle =
          CreateFileW(session->part_path.c_str(), GENERIC_READ | GENERIC_WRITE,
                      FILE_SHARE_READ, nullptr, OPEN_ALWAYS,
                      FILE_ATTRIBUTE_NORMAL, nullptr);
      if (session->part_handle == INVALID_HANDLE_VALUE) {
        session->Close();
        {
          std::lock_guard<std::mutex> lock(state_mutex_);
          if (active_session_ == session) {
            active_session_.reset();
          }
        }
        SetLastError("Failed to open .part file for writing: " + safe_name);
        break;
      }

      std::vector<uint8_t> bitmask = session->GetBitmaskCopy();
      std::vector<uint8_t> accept_payload;
      WriteBe32(accept_payload, total_chunks);
      accept_payload.insert(accept_payload.end(), bitmask.begin(), bitmask.end());
      Frame accept{FrameType::kAccept, tx_nonce++, std::move(accept_payload)};
      if (!SendFrame(sock, accept)) {
        session->Close();
        std::lock_guard<std::mutex> lock(state_mutex_);
        if (active_session_ == session) {
          active_session_.reset();
        }
        break;
      }
      continue;
    }

    if (frame.type == FrameType::kChunkData) {
      std::shared_ptr<TransferSession> session;
      {
        std::lock_guard<std::mutex> lock(state_mutex_);
        session = active_session_;
      }
      if (session && !is_owner(session)) {
        SetLastError("Rejected CHUNK_DATA from unauthorized peer: " +
                     (client_ip.empty() ? std::string("unknown") : client_ip));
        uint32_t reject_idx = frame.payload.size() >= 4
                                  ? ReadBe32(frame.payload.data())
                                  : 0xFFFFFFFFU;
        std::vector<uint8_t> ack_payload;
        WriteBe32(ack_payload, reject_idx);
        ack_payload.push_back(0);
        Frame ack{FrameType::kChunkAck, tx_nonce++, std::move(ack_payload)};
        SendFrame(sock, ack);
        break;
      }
      if (frame.payload.size() < 4) {
        SetLastError("Malformed CHUNK_DATA frame");
        std::vector<uint8_t> ack_payload;
        WriteBe32(ack_payload, 0xFFFFFFFFU);
        ack_payload.push_back(0);
        Frame ack{FrameType::kChunkAck, tx_nonce++, std::move(ack_payload)};
        SendFrame(sock, ack);
        break;
      }
      uint32_t chunk_index = ReadBe32(frame.payload.data());
      const uint8_t* chunk_bytes = frame.payload.data() + 4;
      size_t chunk_len = frame.payload.size() - 4;

      std::string err;
      bool ok = session && session->WriteChunk(chunk_index, chunk_bytes,
                                               chunk_len, &err);
      if (ok) {
        bytes_received_.fetch_add(chunk_len);
      } else if (!err.empty()) {
        SetLastError(err);
      } else {
        SetLastError("Received CHUNK_DATA before MANIFEST");
      }

      std::vector<uint8_t> ack_payload;
      WriteBe32(ack_payload, chunk_index);
      ack_payload.push_back(ok ? 1 : 0);
      Frame ack{FrameType::kChunkAck, tx_nonce++, std::move(ack_payload)};
      if (!SendFrame(sock, ack)) {
        break;
      }
      if (!ok) {
        break;
      }
      continue;
    }

    if (frame.type == FrameType::kComplete) {
      std::shared_ptr<TransferSession> session;
      {
        std::lock_guard<std::mutex> lock(state_mutex_);
        session = active_session_;
      }
      if (session && !is_owner(session)) {
        SetLastError("Rejected COMPLETE from unauthorized peer: " +
                     (client_ip.empty() ? std::string("unknown") : client_ip));
        Frame done{FrameType::kComplete, tx_nonce++, {0}};
        SendFrame(sock, done);
        break;
      }
      std::string err;
      bool ok = session && session->VerifyAndCommit(&err);
      if (session) {
        session->Close();
        std::lock_guard<std::mutex> lock(state_mutex_);
        if (active_session_ == session) {
          active_session_.reset();
        }
      }
      if (!ok && !err.empty()) {
        SetLastError(err);
      }

      Frame done{FrameType::kComplete, tx_nonce++, {static_cast<uint8_t>(ok ? 1 : 0)}};
      SendFrame(sock, done);
      break;
    }

    if (frame.type == FrameType::kCancelFile ||
        frame.type == FrameType::kCancelAll) {
      std::shared_ptr<TransferSession> session_to_close;
      bool rejected = false;
      {
        std::lock_guard<std::mutex> lock(state_mutex_);
        if (active_session_) {
          if (is_owner(active_session_)) {
            session_to_close = std::move(active_session_);
          } else {
            rejected = true;
          }
        }
      }
      if (rejected) {
        SetLastError("Rejected CANCEL from unauthorized peer: " +
                     (client_ip.empty() ? std::string("unknown") : client_ip));
        break;
      }
      if (session_to_close) {
        session_to_close->Close();
      }
      break;
    }
  }

  CloseActiveSocket(client_sock);
  active_transfers_.fetch_sub(1);
}

bool WindowsHyperBeamEngine::SendFile(const std::string& host,
                                      int port,
                                      const std::string& file_path) {
  if (disposed_.load()) return false;
  if (host.empty() || file_path.empty() || port <= 0 || port > 65535) {
    SetLastError("Invalid host, port, or filePath for SendFile");
    return false;
  }
  std::wstring wide_path = Utf8ToWide(file_path);
  DWORD attrs = GetFileAttributesW(wide_path.c_str());
  if (attrs == INVALID_FILE_ATTRIBUTES || (attrs & FILE_ATTRIBUTE_DIRECTORY) != 0) {
    SetLastError("Source file does not exist or is a directory: " + file_path);
    return false;
  }
  if (!EnsureWsaInitialized()) {
    return false;
  }

  {
    auto done = std::make_shared<std::atomic<bool>>(false);
    std::lock_guard<std::mutex> lock(state_mutex_);
    if (disposed_.load()) return false;
    runtime_->ReapFinishedLocked();
    if (runtime_->worker_threads.size() >= kMaxWorkerThreads) {
      last_error_ = "Too many concurrent HyperBeam transfers";
      return false;
    }
    runtime_->worker_threads.push_back(RuntimeState::TrackedThread{
        std::thread([this, host, port, file_path, done]() {
          SendFileWorker(host, port, file_path);
          done->store(true);
        }),
        done});
  }
  return true;
}

void WindowsHyperBeamEngine::SendFileWorker(std::string host,
                                            int port,
                                            std::string file_path) {
  active_transfers_.fetch_add(1);
  SetLastError("");
  SOCKET control_sock = INVALID_SOCKET;

  auto cleanup = [&]() {
    if (control_sock != INVALID_SOCKET) {
      CloseActiveSocket(static_cast<uintptr_t>(control_sock));
      control_sock = INVALID_SOCKET;
    }
    active_transfers_.fetch_sub(1);
  };

  std::wstring wide_path = Utf8ToWide(file_path);
  HANDLE size_handle = CreateFileW(wide_path.c_str(), GENERIC_READ,
                                   FILE_SHARE_READ, nullptr, OPEN_EXISTING,
                                   FILE_ATTRIBUTE_NORMAL, nullptr);
  if (size_handle == INVALID_HANDLE_VALUE) {
    SetLastError("Failed to open source file: " + file_path);
    cleanup();
    return;
  }

  LARGE_INTEGER size_li{};
  bool got_size = GetFileSizeEx(size_handle, &size_li) && size_li.QuadPart >= 0;
  CloseHandle(size_handle);
  if (!got_size) {
    SetLastError("Failed to query source file size: " + file_path);
    cleanup();
    return;
  }

  uint64_t file_size = static_cast<uint64_t>(size_li.QuadPart);
  uint32_t chunk_size = AdaptiveChunkSize(file_size);
  uint32_t total_chunks =
      file_size == 0
          ? 0
          : static_cast<uint32_t>(((file_size - 1) / chunk_size) + 1);

  std::string raw_name = ExtractBaseName(file_path);
  std::string safe_name;
  if (!SanitizeFilename(raw_name, &safe_name)) {
    SetLastError("Source filename rejected by sanitizer: " + raw_name);
    cleanup();
    return;
  }

  std::string sha256_hex = ComputeSha256Hex(wide_path);
  if (sha256_hex.empty()) {
    SetLastError("Failed to compute SHA-256 of source file: " + file_path);
    cleanup();
    return;
  }

  control_sock = ConnectHyperBeamSocket(host, port);
  if (control_sock == INVALID_SOCKET) {
    SetLastError("Failed to connect to " + host + ":" + std::to_string(port));
    cleanup();
    return;
  }
  RegisterActiveSocket(static_cast<uintptr_t>(control_sock));

  std::atomic<uint64_t> tx_nonce{1};
  std::vector<uint8_t> manifest_payload;
  WriteBe32(manifest_payload, static_cast<uint32_t>(safe_name.size()));
  manifest_payload.insert(manifest_payload.end(), safe_name.begin(),
                          safe_name.end());
  WriteBe64(manifest_payload, file_size);
  WriteBe32(manifest_payload, chunk_size);
  WriteBe32(manifest_payload, total_chunks);
  WriteBe32(manifest_payload, static_cast<uint32_t>(sha256_hex.size()));
  manifest_payload.insert(manifest_payload.end(), sha256_hex.begin(),
                          sha256_hex.end());

  Frame manifest{FrameType::kManifest, tx_nonce.fetch_add(1),
                 std::move(manifest_payload)};
  if (!SendFrame(control_sock, manifest)) {
    SetLastError("Failed to send MANIFEST frame");
    cleanup();
    return;
  }

  Frame accept_frame;
  if (!RecvFrame(control_sock, &accept_frame) ||
      accept_frame.type != FrameType::kAccept) {
    SetLastError("Did not receive ACCEPT frame from peer");
    cleanup();
    return;
  }
  if (accept_frame.payload.size() < 4 + BitmaskByteCount(total_chunks)) {
    SetLastError("Malformed ACCEPT bitmask");
    cleanup();
    return;
  }
  if (ReadBe32(accept_frame.payload.data()) != total_chunks) {
    SetLastError("ACCEPT totalChunks mismatch");
    cleanup();
    return;
  }
  std::vector<uint8_t> resume_mask(
      accept_frame.payload.begin() + 4,
      accept_frame.payload.begin() + 4 +
          static_cast<ptrdiff_t>(BitmaskByteCount(total_chunks)));

  std::vector<uint32_t> missing;
  missing.reserve(total_chunks);
  for (uint32_t idx = 0; idx < total_chunks; ++idx) {
    if (!IsBitSet(resume_mask, idx)) {
      missing.push_back(idx);
    }
  }

  if (!missing.empty()) {
    size_t worker_count = std::min<size_t>(kMaxParallelSendStreams, missing.size());
    std::atomic<uint32_t> next_pos{0};
    std::atomic<bool> failed{false};
    std::mutex error_mutex;
    std::string first_error;

    auto record_error = [&](const std::string& msg) {
      bool expected = false;
      if (failed.compare_exchange_strong(expected, true)) {
        std::lock_guard<std::mutex> lock(error_mutex);
        first_error = msg;
      }
    };

    std::vector<std::thread> workers;
    workers.reserve(worker_count);
    for (size_t w = 0; w < worker_count; ++w) {
      workers.emplace_back([&]() {
        SOCKET ws = ConnectHyperBeamSocket(host, port);
        if (ws == INVALID_SOCKET) {
          record_error("Worker failed to connect to " + host + ":" +
                       std::to_string(port));
          return;
        }
        RegisterActiveSocket(static_cast<uintptr_t>(ws));
        HANDLE fh = CreateFileW(wide_path.c_str(), GENERIC_READ,
                                FILE_SHARE_READ, nullptr, OPEN_EXISTING,
                                FILE_ATTRIBUTE_NORMAL, nullptr);
        if (fh == INVALID_HANDLE_VALUE) {
          CloseActiveSocket(static_cast<uintptr_t>(ws));
          record_error("Worker failed to open source file: " + file_path);
          return;
        }

        std::vector<uint8_t> chunk_buf(chunk_size);
        while (!disposed_.load() && !failed.load()) {
          uint32_t pos = next_pos.fetch_add(1);
          if (pos >= missing.size()) break;
          uint32_t idx = missing[pos];

          uint64_t offset = static_cast<uint64_t>(idx) * chunk_size;
          uint32_t to_read = static_cast<uint32_t>(
              std::min<uint64_t>(chunk_size, file_size - offset));

          LARGE_INTEGER seek_li{};
          seek_li.QuadPart = static_cast<LONGLONG>(offset);
          if (!SetFilePointerEx(fh, seek_li, nullptr, FILE_BEGIN)) {
            record_error("Failed to seek source file");
            break;
          }
          DWORD bytes_read = 0;
          if (!ReadFile(fh, chunk_buf.data(), to_read, &bytes_read, nullptr) ||
              bytes_read != to_read) {
            record_error("Failed to read source file chunk");
            break;
          }

          std::vector<uint8_t> chunk_payload;
          chunk_payload.reserve(4 + to_read);
          WriteBe32(chunk_payload, idx);
          chunk_payload.insert(chunk_payload.end(), chunk_buf.begin(),
                               chunk_buf.begin() + to_read);

          Frame data_frame{FrameType::kChunkData, tx_nonce.fetch_add(1),
                           std::move(chunk_payload)};
          if (!SendFrame(ws, data_frame)) {
            record_error("Failed to send CHUNK_DATA frame");
            break;
          }

          Frame ack_frame;
          if (!RecvFrame(ws, &ack_frame) ||
              ack_frame.type != FrameType::kChunkAck ||
              ack_frame.payload.size() < 5 ||
              ReadBe32(ack_frame.payload.data()) != idx ||
              ack_frame.payload[4] != 1) {
            record_error("Missing or mismatched CHUNK_ACK");
            break;
          }

          bytes_sent_.fetch_add(to_read);
        }

        CloseHandle(fh);
        CloseActiveSocket(static_cast<uintptr_t>(ws));
      });
    }

    for (auto& t : workers) {
      if (t.joinable()) t.join();
    }

    if (failed.load()) {
      std::lock_guard<std::mutex> lock(error_mutex);
      SetLastError(first_error.empty() ? "Parallel transfer worker failed"
                                       : first_error);
      cleanup();
      return;
    }
    if (disposed_.load()) {
      SetLastError("Transfer cancelled during dispose");
      cleanup();
      return;
    }
  }

  Frame complete{FrameType::kComplete, tx_nonce.fetch_add(1), {}};
  if (!SendFrame(control_sock, complete)) {
    SetLastError("Failed to send COMPLETE frame");
    cleanup();
    return;
  }

  Frame complete_ack;
  if (!RecvFrame(control_sock, &complete_ack) ||
      complete_ack.type != FrameType::kComplete ||
      complete_ack.payload.empty() || complete_ack.payload[0] != 1) {
    SetLastError("Receiver rejected COMPLETE verification");
    cleanup();
    return;
  }

  cleanup();
}

HyperBeamStatus WindowsHyperBeamEngine::GetStatus() const {
  HyperBeamStatus status;
  {
    std::lock_guard<std::mutex> lock(state_mutex_);
    status.running = server_running_;
    status.port = server_port_;
    status.save_dir = save_dir_;
    status.last_error = last_error_;
  }
  status.active_transfers = active_transfers_.load();
  status.bytes_sent = bytes_sent_.load();
  status.bytes_received = bytes_received_.load();
  status.encrypted_capable = true;
  status.crypto_self_test_ok = crypto_self_test_ok_;
  return status;
}

void WindowsHyperBeamEngine::Dispose() {
  disposed_.store(true);
  StopServer();

  std::vector<SOCKET> sockets_to_close;
  std::vector<std::thread> threads_to_join;
  {
    std::lock_guard<std::mutex> lock(state_mutex_);
    for (uintptr_t s : runtime_->active_sockets) {
      sockets_to_close.push_back(static_cast<SOCKET>(s));
    }
    runtime_->active_sockets.clear();
    for (auto& entry : runtime_->worker_threads) {
      if (entry.thread.joinable()) {
        threads_to_join.push_back(std::move(entry.thread));
      }
    }
    runtime_->worker_threads.clear();
  }
  for (SOCKET s : sockets_to_close) {
    shutdown(s, SD_BOTH);
    closesocket(s);
  }
  for (auto& t : threads_to_join) {
    if (t.joinable()) t.join();
  }

  std::lock_guard<std::mutex> lock(state_mutex_);
  if (wsa_initialized_) {
    WSACleanup();
    wsa_initialized_ = false;
  }
}
