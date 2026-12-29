#include "windows_hyperbeam_engine.h"

#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <winsock2.h>
#include <ws2tcpip.h>
#include <windows.h>

#include <algorithm>
#include <cctype>
#include <cstring>
#include <thread>
#include <utility>

namespace {

constexpr uint64_t kFourMb = 4ULL * 1024ULL * 1024ULL;
constexpr uint64_t kFiveHundredMb = 500ULL * 1024ULL * 1024ULL;

void WriteBe16(std::vector<uint8_t>& out, uint16_t val) {
  out.push_back(static_cast<uint8_t>((val >> 8) & 0xFF));
  out.push_back(static_cast<uint8_t>(val & 0xFF));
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

uint16_t ReadBe16(const uint8_t* p) {
  return static_cast<uint16_t>((static_cast<uint16_t>(p[0]) << 8) |
                               static_cast<uint16_t>(p[1]));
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
  HANDLE h = CreateFileW(resume_path.c_str(), GENERIC_WRITE, 0, nullptr,
                         CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
  if (h == INVALID_HANDLE_VALUE) return false;
  DWORD written = 0;
  BOOL ok = TRUE;
  if (!mask.empty()) {
    ok = WriteFile(h, mask.data(), static_cast<DWORD>(mask.size()), &written, nullptr) &&
         written == static_cast<DWORD>(mask.size());
  }
  CloseHandle(h);
  return ok == TRUE;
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

bool EnsureDirectoryExists(const std::wstring& dir) {
  if (dir.empty()) return false;
  DWORD attrs = GetFileAttributesW(dir.c_str());
  if (attrs != INVALID_FILE_ATTRIBUTES) {
    return (attrs & FILE_ATTRIBUTE_DIRECTORY) != 0;
  }
  if (CreateDirectoryW(dir.c_str(), nullptr)) {
    return true;
  }
  return GetLastError() == ERROR_ALREADY_EXISTS;
}

std::string FormatWsaError(const char* prefix, int code) {
  return std::string(prefix) + " (WSA error " + std::to_string(code) + ")";
}

}  // namespace

WindowsHyperBeamEngine::WindowsHyperBeamEngine() = default;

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
    if (ch < 0x20 || ch == '<' || ch == '>' || ch == '"' ||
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

bool WindowsHyperBeamEngine::StartServer(int port, const std::string& save_dir) {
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

  StopServer();

  SOCKET sock = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
  if (sock == INVALID_SOCKET) {
    SetLastError(FormatWsaError("Failed to create listen socket", WSAGetLastError()));
    return false;
  }

  BOOL reuse = TRUE;
  setsockopt(sock, SOL_SOCKET, SO_REUSEADDR,
             reinterpret_cast<const char*>(&reuse), sizeof(reuse));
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
  }

  std::thread([this, sock_ptr = static_cast<uintptr_t>(sock), save_dir]() {
    AcceptLoop(sock_ptr, save_dir);
  }).detach();

  return true;
}

void WindowsHyperBeamEngine::StopServer() {
  SOCKET sock_to_close = INVALID_SOCKET;
  {
    std::lock_guard<std::mutex> lock(state_mutex_);
    if (listen_socket_ != static_cast<uintptr_t>(~0ULL)) {
      sock_to_close = static_cast<SOCKET>(listen_socket_);
      listen_socket_ = static_cast<uintptr_t>(~0ULL);
    }
    server_running_ = false;
  }
  if (sock_to_close != INVALID_SOCKET) {
    closesocket(sock_to_close);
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
    std::thread([this, c = static_cast<uintptr_t>(client_sock), save_dir]() {
      HandleClient(c, save_dir);
    }).detach();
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

  std::wstring wide_save_dir = Utf8ToWide(save_dir);
  std::wstring part_path;
  std::wstring resume_path;
  std::wstring final_path;
  HANDLE part_handle = INVALID_HANDLE_VALUE;

  uint64_t file_size = 0;
  uint32_t chunk_size = 0;
  uint32_t total_chunks = 0;
  std::vector<uint8_t> resume_mask;
  uint64_t tx_nonce = 1;
  bool manifest_received = false;

  auto close_part_file = [&]() {
    if (part_handle != INVALID_HANDLE_VALUE) {
      FlushFileBuffers(part_handle);
      CloseHandle(part_handle);
      part_handle = INVALID_HANDLE_VALUE;
    }
  };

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
      close_part_file();
      if (frame.payload.size() < 18) {
        SetLastError("Malformed MANIFEST frame");
        break;
      }
      file_size = ReadBe64(frame.payload.data());
      chunk_size = ReadBe32(frame.payload.data() + 8);
      total_chunks = ReadBe32(frame.payload.data() + 12);
      uint16_t name_len = ReadBe16(frame.payload.data() + 16);
      if (frame.payload.size() != static_cast<size_t>(18 + name_len)) {
        SetLastError("MANIFEST filename length mismatch");
        break;
      }
      if (chunk_size == 0 || chunk_size > kChunk4Mb) {
        SetLastError("Invalid chunkSize in MANIFEST");
        break;
      }
      uint64_t expected_chunks =
          file_size == 0 ? 0 : ((file_size + chunk_size - 1) / chunk_size);
      if (expected_chunks != total_chunks) {
        SetLastError("MANIFEST totalChunks mismatch");
        break;
      }

      std::string raw_name(reinterpret_cast<const char*>(frame.payload.data() + 18),
                           name_len);
      std::string safe_name;
      if (!SanitizeFilename(raw_name, &safe_name)) {
        SetLastError("Rejected unsafe filename in MANIFEST");
        Frame cancel{FrameType::kCancelFile, tx_nonce++, {}};
        SendFrame(sock, cancel);
        break;
      }

      std::wstring wide_name = Utf8ToWide(safe_name);
      final_path = JoinPath(wide_save_dir, wide_name);
      part_path = final_path + L".part";
      resume_path = final_path + L".resume";

      LoadResumeMask(resume_path, total_chunks, &resume_mask);

      part_handle = CreateFileW(part_path.c_str(), GENERIC_READ | GENERIC_WRITE,
                                FILE_SHARE_READ, nullptr, OPEN_ALWAYS,
                                FILE_ATTRIBUTE_NORMAL, nullptr);
      if (part_handle == INVALID_HANDLE_VALUE) {
        SetLastError("Failed to open .part file for writing: " + safe_name);
        break;
      }

      manifest_received = true;

      std::vector<uint8_t> accept_payload;
      WriteBe32(accept_payload, total_chunks);
      accept_payload.insert(accept_payload.end(), resume_mask.begin(), resume_mask.end());
      Frame accept{FrameType::kAccept, tx_nonce++, std::move(accept_payload)};
      if (!SendFrame(sock, accept)) {
        break;
      }
      continue;
    }

    if (frame.type == FrameType::kChunkData) {
      if (!manifest_received || part_handle == INVALID_HANDLE_VALUE) {
        SetLastError("Received CHUNK_DATA before MANIFEST");
        break;
      }
      if (frame.payload.size() < 4) {
        SetLastError("Malformed CHUNK_DATA frame");
        break;
      }
      uint32_t chunk_index = ReadBe32(frame.payload.data());
      if (chunk_index >= total_chunks) {
        SetLastError("Out-of-range chunkIndex in CHUNK_DATA");
        break;
      }
      const uint8_t* chunk_bytes = frame.payload.data() + 4;
      size_t chunk_len = frame.payload.size() - 4;
      uint64_t offset = static_cast<uint64_t>(chunk_index) * chunk_size;
      if (offset + chunk_len > file_size) {
        SetLastError("CHUNK_DATA exceeds declared fileSize");
        break;
      }

      LARGE_INTEGER li{};
      li.QuadPart = static_cast<LONGLONG>(offset);
      if (!SetFilePointerEx(part_handle, li, nullptr, FILE_BEGIN)) {
        SetLastError("Failed to seek in .part file");
        break;
      }
      DWORD written = 0;
      if (chunk_len > 0 &&
          (!WriteFile(part_handle, chunk_bytes, static_cast<DWORD>(chunk_len),
                      &written, nullptr) ||
           written != static_cast<DWORD>(chunk_len))) {
        SetLastError("Failed to write chunk to .part file");
        break;
      }

      SetBit(resume_mask, chunk_index);
      SaveResumeMask(resume_path, resume_mask);
      bytes_received_.fetch_add(chunk_len);

      std::vector<uint8_t> ack_payload;
      WriteBe32(ack_payload, chunk_index);
      Frame ack{FrameType::kChunkAck, tx_nonce++, std::move(ack_payload)};
      if (!SendFrame(sock, ack)) {
        break;
      }
      continue;
    }

    if (frame.type == FrameType::kComplete) {
      if (!manifest_received || part_handle == INVALID_HANDLE_VALUE) {
        break;
      }
      if (!AreAllBitsSet(resume_mask, total_chunks)) {
        SetLastError("COMPLETE received before all chunks were acknowledged");
        break;
      }
      LARGE_INTEGER end_li{};
      end_li.QuadPart = static_cast<LONGLONG>(file_size);
      SetFilePointerEx(part_handle, end_li, nullptr, FILE_BEGIN);
      SetEndOfFile(part_handle);
      close_part_file();

      // Atomic rename .part -> final file; never auto-execute received files.
      if (!MoveFileExW(part_path.c_str(), final_path.c_str(),
                       MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH)) {
        SetLastError("Failed to atomically finalize received file");
        break;
      }
      DeleteFileW(resume_path.c_str());

      Frame done{FrameType::kComplete, tx_nonce++, {}};
      SendFrame(sock, done);
      break;
    }

    if (frame.type == FrameType::kCancelFile ||
        frame.type == FrameType::kCancelAll) {
      break;
    }
  }

  close_part_file();
  closesocket(sock);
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

  std::thread([this, host, port, file_path]() {
    SendFileWorker(host, port, file_path);
  }).detach();
  return true;
}

void WindowsHyperBeamEngine::SendFileWorker(std::string host,
                                            int port,
                                            std::string file_path) {
  active_transfers_.fetch_add(1);
  SOCKET sock = INVALID_SOCKET;
  HANDLE file_handle = INVALID_HANDLE_VALUE;

  auto cleanup = [&]() {
    if (file_handle != INVALID_HANDLE_VALUE) {
      CloseHandle(file_handle);
      file_handle = INVALID_HANDLE_VALUE;
    }
    if (sock != INVALID_SOCKET) {
      closesocket(sock);
      sock = INVALID_SOCKET;
    }
    active_transfers_.fetch_sub(1);
  };

  std::wstring wide_path = Utf8ToWide(file_path);
  file_handle = CreateFileW(wide_path.c_str(), GENERIC_READ, FILE_SHARE_READ,
                            nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
  if (file_handle == INVALID_HANDLE_VALUE) {
    SetLastError("Failed to open source file: " + file_path);
    cleanup();
    return;
  }

  LARGE_INTEGER size_li{};
  if (!GetFileSizeEx(file_handle, &size_li) || size_li.QuadPart < 0) {
    SetLastError("Failed to query source file size: " + file_path);
    cleanup();
    return;
  }
  uint64_t file_size = static_cast<uint64_t>(size_li.QuadPart);
  uint32_t chunk_size = AdaptiveChunkSize(file_size);
  uint32_t total_chunks =
      file_size == 0 ? 0 : static_cast<uint32_t>((file_size + chunk_size - 1) / chunk_size);

  std::string raw_name = ExtractBaseName(file_path);
  std::string safe_name;
  if (!SanitizeFilename(raw_name, &safe_name)) {
    SetLastError("Source filename rejected by sanitizer: " + raw_name);
    cleanup();
    return;
  }

  addrinfo hints{};
  hints.ai_family = AF_UNSPEC;
  hints.ai_socktype = SOCK_STREAM;
  hints.ai_protocol = IPPROTO_TCP;
  std::string port_str = std::to_string(port);
  addrinfo* result = nullptr;
  int rc = getaddrinfo(host.c_str(), port_str.c_str(), &hints, &result);
  if (rc != 0 || !result) {
    SetLastError("Failed to resolve host: " + host);
    cleanup();
    return;
  }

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

  if (sock == INVALID_SOCKET) {
    SetLastError("Failed to connect to " + host + ":" + port_str);
    cleanup();
    return;
  }

  uint64_t tx_nonce = 1;
  std::vector<uint8_t> manifest_payload;
  WriteBe64(manifest_payload, file_size);
  WriteBe32(manifest_payload, chunk_size);
  WriteBe32(manifest_payload, total_chunks);
  WriteBe16(manifest_payload, static_cast<uint16_t>(safe_name.size()));
  manifest_payload.insert(manifest_payload.end(), safe_name.begin(), safe_name.end());

  Frame manifest{FrameType::kManifest, tx_nonce++, std::move(manifest_payload)};
  if (!SendFrame(sock, manifest)) {
    SetLastError("Failed to send MANIFEST frame");
    cleanup();
    return;
  }

  Frame accept_frame;
  if (!RecvFrame(sock, &accept_frame) || accept_frame.type != FrameType::kAccept) {
    SetLastError("Did not receive ACCEPT frame from peer");
    cleanup();
    return;
  }
  if (accept_frame.payload.size() < 4 + BitmaskByteCount(total_chunks)) {
    SetLastError("Malformed ACCEPT bitmask");
    cleanup();
    return;
  }
  std::vector<uint8_t> resume_mask(
      accept_frame.payload.begin() + 4,
      accept_frame.payload.begin() + 4 + static_cast<ptrdiff_t>(BitmaskByteCount(total_chunks)));

  std::vector<uint8_t> chunk_buf(chunk_size);
  for (uint32_t idx = 0; idx < total_chunks; ++idx) {
    if (disposed_.load()) break;
    if (IsBitSet(resume_mask, idx)) continue;

    uint64_t offset = static_cast<uint64_t>(idx) * chunk_size;
    uint32_t to_read = static_cast<uint32_t>(
        std::min<uint64_t>(chunk_size, file_size - offset));

    LARGE_INTEGER seek_li{};
    seek_li.QuadPart = static_cast<LONGLONG>(offset);
    if (!SetFilePointerEx(file_handle, seek_li, nullptr, FILE_BEGIN)) {
      SetLastError("Failed to seek source file");
      cleanup();
      return;
    }
    DWORD bytes_read = 0;
    if (!ReadFile(file_handle, chunk_buf.data(), to_read, &bytes_read, nullptr) ||
        bytes_read != to_read) {
      SetLastError("Failed to read source file chunk");
      cleanup();
      return;
    }

    std::vector<uint8_t> chunk_payload;
    chunk_payload.reserve(4 + to_read);
    WriteBe32(chunk_payload, idx);
    chunk_payload.insert(chunk_payload.end(), chunk_buf.begin(),
                         chunk_buf.begin() + to_read);

    Frame data_frame{FrameType::kChunkData, tx_nonce++, std::move(chunk_payload)};
    if (!SendFrame(sock, data_frame)) {
      SetLastError("Failed to send CHUNK_DATA frame");
      cleanup();
      return;
    }

    Frame ack_frame;
    if (!RecvFrame(sock, &ack_frame) || ack_frame.type != FrameType::kChunkAck ||
        ack_frame.payload.size() < 4 || ReadBe32(ack_frame.payload.data()) != idx) {
      SetLastError("Missing or mismatched CHUNK_ACK");
      cleanup();
      return;
    }

    bytes_sent_.fetch_add(to_read);
  }

  Frame complete{FrameType::kComplete, tx_nonce++, {}};
  if (!SendFrame(sock, complete)) {
    SetLastError("Failed to send COMPLETE frame");
    cleanup();
    return;
  }

  Frame complete_ack;
  if (!RecvFrame(sock, &complete_ack) || complete_ack.type != FrameType::kComplete) {
    SetLastError("Did not receive COMPLETE acknowledgment");
    cleanup();
    return;
  }

  SetLastError("");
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
  return status;
}

void WindowsHyperBeamEngine::Dispose() {
  disposed_.store(true);
  StopServer();

  std::lock_guard<std::mutex> lock(state_mutex_);
  if (wsa_initialized_) {
    WSACleanup();
    wsa_initialized_ = false;
  }
}
