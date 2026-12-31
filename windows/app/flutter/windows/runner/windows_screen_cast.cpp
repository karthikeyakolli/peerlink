#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <winsock2.h>
#include <ws2tcpip.h>
#include <windows.h>
#include <bcrypt.h>
#include <objidl.h>
#include <gdiplus.h>

#include "windows_screen_cast.h"
#include "windows_network_accel.h"

#include <algorithm>
#include <chrono>
#include <cstdio>
#include <sstream>
#include <vector>

namespace {

int GetJpegEncoderClsid(CLSID* pClsid) {
  UINT num = 0;
  UINT size = 0;
  Gdiplus::GetImageEncodersSize(&num, &size);
  if (size == 0) return -1;
  std::vector<BYTE> buffer(size);
  auto* info = reinterpret_cast<Gdiplus::ImageCodecInfo*>(buffer.data());
  Gdiplus::GetImageEncoders(num, size, info);
  for (UINT i = 0; i < num; ++i) {
    if (wcscmp(info[i].MimeType, L"image/jpeg") == 0) {
      *pClsid = info[i].Clsid;
      return static_cast<int>(i);
    }
  }
  return -1;
}

std::string ExtractQueryParam(const std::string& target, const std::string& key) {
  const auto qpos = target.find('?');
  if (qpos == std::string::npos) return {};
  const std::string query = target.substr(qpos + 1);
  const std::string needle = key + "=";
  size_t pos = 0;
  while (pos < query.size()) {
    size_t amp = query.find('&', pos);
    std::string part = (amp == std::string::npos)
                           ? query.substr(pos)
                           : query.substr(pos, amp - pos);
    if (part.rfind(needle, 0) == 0) {
      return part.substr(needle.size());
    }
    if (amp == std::string::npos) break;
    pos = amp + 1;
  }
  return {};
}

}  // namespace

WindowsScreenCastServer::WindowsScreenCastServer() = default;

WindowsScreenCastServer::~WindowsScreenCastServer() { Stop(); }

bool WindowsScreenCastServer::ConstantTimeEquals(const std::string& a,
                                                   const std::string& b) {
  if (a.size() != b.size() || a.empty()) return false;
  unsigned char diff = 0;
  for (size_t i = 0; i < a.size(); ++i) {
    diff |= static_cast<unsigned char>(a[i] ^ b[i]);
  }
  return diff == 0;
}

std::string WindowsScreenCastServer::GenerateHexToken(size_t bytes) {
  std::vector<unsigned char> buf(bytes);
  if (BCryptGenRandom(nullptr, buf.data(), static_cast<ULONG>(buf.size()),
                      BCRYPT_USE_SYSTEM_PREFERRED_RNG) != 0) {
    // Fallback pseudo-entropy only if CNG fails.
    const auto ticks = GetTickCount64();
    for (size_t i = 0; i < bytes; ++i) {
      buf[i] = static_cast<unsigned char>((ticks >> ((i % 8) * 8)) ^ (i * 37));
    }
  }
  static const char kHex[] = "0123456789abcdef";
  std::string out;
  out.reserve(bytes * 2);
  for (unsigned char b : buf) {
    out.push_back(kHex[(b >> 4) & 0xF]);
    out.push_back(kHex[b & 0xF]);
  }
  return out;
}

std::string WindowsScreenCastServer::DetectBestLanIp() {
  const auto adapters = EnumerateActiveNetworkAdapters();
  if (!adapters.empty()) {
    return adapters.front().ip;
  }
  return "127.0.0.1";
}

bool WindowsScreenCastServer::Start(int port) {
  if (running_.load()) return true;
  if (port < 1024 || port > 65535) port = 8790;

  WSADATA wsa{};
  if (WSAStartup(MAKEWORD(2, 2), &wsa) != 0) {
    std::lock_guard<std::mutex> lock(state_mutex_);
    last_error_ = "Winsock init failed";
    return false;
  }

  Gdiplus::GdiplusStartupInput startup_input;
  if (Gdiplus::GdiplusStartup(&gdiplus_token_, &startup_input, nullptr) !=
      Gdiplus::Ok) {
    std::lock_guard<std::mutex> lock(state_mutex_);
    last_error_ = "GDI+ init failed";
    WSACleanup();
    return false;
  }

  SOCKET sock = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
  if (sock == INVALID_SOCKET) {
    std::lock_guard<std::mutex> lock(state_mutex_);
    last_error_ = "Socket create failed";
    Gdiplus::GdiplusShutdown(gdiplus_token_);
    gdiplus_token_ = 0;
    WSACleanup();
    return false;
  }

  BOOL reuse = TRUE;
  setsockopt(sock, SOL_SOCKET, SO_REUSEADDR,
             reinterpret_cast<const char*>(&reuse), sizeof(reuse));

  sockaddr_in addr{};
  addr.sin_family = AF_INET;
  addr.sin_addr.s_addr = INADDR_ANY;
  addr.sin_port = htons(static_cast<u_short>(port));

  if (bind(sock, reinterpret_cast<sockaddr*>(&addr), sizeof(addr)) ==
          SOCKET_ERROR ||
      listen(sock, 8) == SOCKET_ERROR) {
    std::lock_guard<std::mutex> lock(state_mutex_);
    last_error_ = "Port unavailable";
    closesocket(sock);
    Gdiplus::GdiplusShutdown(gdiplus_token_);
    gdiplus_token_ = 0;
    WSACleanup();
    return false;
  }

  {
    std::lock_guard<std::mutex> lock(state_mutex_);
    port_ = port;
    token_ = GenerateHexToken(16);
    lan_ip_ = DetectBestLanIp();
    last_error_.clear();
    frames_sent_ = 0;
    active_viewers_ = 0;
    listen_socket_ = static_cast<uintptr_t>(sock);
    running_ = true;
  }

  accept_thread_ = std::thread([this]() { AcceptLoop(); });
  return true;
}

void WindowsScreenCastServer::Stop() {
  const bool was_running = running_.exchange(false);
  SOCKET sock = INVALID_SOCKET;
  {
    std::lock_guard<std::mutex> lock(state_mutex_);
    sock = static_cast<SOCKET>(listen_socket_);
    listen_socket_ = static_cast<uintptr_t>(INVALID_SOCKET);
  }
  if (sock != INVALID_SOCKET) {
    closesocket(sock);
  }
  if (accept_thread_.joinable()) {
    accept_thread_.join();
  }
  if (was_running) {
    if (gdiplus_token_ != 0) {
      Gdiplus::GdiplusShutdown(gdiplus_token_);
      gdiplus_token_ = 0;
    }
    WSACleanup();
  }
}

void WindowsScreenCastServer::AcceptLoop() {
  while (running_.load()) {
    SOCKET listen_sock = INVALID_SOCKET;
    {
      std::lock_guard<std::mutex> lock(state_mutex_);
      listen_sock = static_cast<SOCKET>(listen_socket_);
    }
    if (listen_sock == INVALID_SOCKET) break;

    sockaddr_in client_addr{};
    int addr_len = sizeof(client_addr);
    SOCKET client =
        accept(listen_sock, reinterpret_cast<sockaddr*>(&client_addr), &addr_len);
    if (client == INVALID_SOCKET) {
      if (!running_.load()) break;
      continue;
    }

    std::thread([this, c = static_cast<uintptr_t>(client)]() {
      HandleClient(c);
    }).detach();
  }
}

bool WindowsScreenCastServer::CapturePrimaryScreenJpeg(std::string* out_jpeg,
                                                       int quality) {
  if (!out_jpeg) return false;
  out_jpeg->clear();

  const int src_w = GetSystemMetrics(SM_CXSCREEN);
  const int src_h = GetSystemMetrics(SM_CYSCREEN);
  if (src_w <= 0 || src_h <= 0) return false;

  const int max_w = 1280;
  const int dst_w = (src_w > max_w) ? max_w : src_w;
  const int dst_h = (src_w > max_w) ? (src_h * max_w / src_w) : src_h;

  HDC screen_dc = GetDC(nullptr);
  if (!screen_dc) return false;
  HDC mem_dc = CreateCompatibleDC(screen_dc);
  HBITMAP bmp = CreateCompatibleBitmap(screen_dc, dst_w, dst_h);
  if (!mem_dc || !bmp) {
    if (bmp) DeleteObject(bmp);
    if (mem_dc) DeleteDC(mem_dc);
    ReleaseDC(nullptr, screen_dc);
    return false;
  }

  HGDIOBJ old_obj = SelectObject(mem_dc, bmp);
  SetStretchBltMode(mem_dc, HALFTONE);
  StretchBlt(mem_dc, 0, 0, dst_w, dst_h, screen_dc, 0, 0, src_w, src_h, SRCCOPY);
  SelectObject(mem_dc, old_obj);
  ReleaseDC(nullptr, screen_dc);

  CLSID jpeg_clsid{};
  bool ok = false;
  if (GetJpegEncoderClsid(&jpeg_clsid) >= 0) {
    Gdiplus::Bitmap gdip_bmp(bmp, nullptr);
    IStream* stream = nullptr;
    if (CreateStreamOnHGlobal(nullptr, TRUE, &stream) == S_OK && stream) {
      Gdiplus::EncoderParameters params{};
      params.Count = 1;
      params.Parameter[0].Guid = Gdiplus::EncoderQuality;
      params.Parameter[0].Type = Gdiplus::EncoderParameterValueTypeLong;
      params.Parameter[0].NumberOfValues = 1;
      ULONG q = static_cast<ULONG>(std::clamp(quality, 25, 90));
      params.Parameter[0].Value = &q;

      if (gdip_bmp.Save(stream, &jpeg_clsid, &params) == Gdiplus::Ok) {
        STATSTG stat{};
        if (stream->Stat(&stat, STATFLAG_NONAME) == S_OK &&
            stat.cbSize.QuadPart > 0 && stat.cbSize.QuadPart < 8 * 1024 * 1024) {
          LARGE_INTEGER zero{};
          stream->Seek(zero, STREAM_SEEK_SET, nullptr);
          const size_t len = static_cast<size_t>(stat.cbSize.QuadPart);
          out_jpeg->resize(len);
          ULONG read_bytes = 0;
          if (stream->Read(out_jpeg->data(), static_cast<ULONG>(len),
                           &read_bytes) == S_OK &&
              read_bytes > 0) {
            out_jpeg->resize(read_bytes);
            ok = true;
          }
        }
      }
      stream->Release();
    }
  }

  DeleteObject(bmp);
  DeleteDC(mem_dc);
  return ok;
}

void WindowsScreenCastServer::HandleClient(uintptr_t client_socket) {
  SOCKET client = static_cast<SOCKET>(client_socket);
  DWORD timeout_ms = 5000;
  setsockopt(client, SOL_SOCKET, SO_RCVTIMEO,
             reinterpret_cast<const char*>(&timeout_ms), sizeof(timeout_ms));
  setsockopt(client, SOL_SOCKET, SO_SNDTIMEO,
             reinterpret_cast<const char*>(&timeout_ms), sizeof(timeout_ms));

  char req_buf[2048]{};
  int got = recv(client, req_buf, sizeof(req_buf) - 1, 0);
  if (got <= 0) {
    closesocket(client);
    return;
  }

  std::istringstream iss(std::string(req_buf, static_cast<size_t>(got)));
  std::string method, target;
  iss >> method >> target;

  std::string expected_token;
  {
    std::lock_guard<std::mutex> lock(state_mutex_);
    expected_token = token_;
  }

  const std::string supplied = ExtractQueryParam(target, "t");
  if (!ConstantTimeEquals(supplied, expected_token)) {
    const char* k403 =
        "HTTP/1.1 403 Forbidden\r\n"
        "Content-Type: text/plain\r\n"
        "X-Content-Type-Options: nosniff\r\n"
        "Connection: close\r\n\r\nInvalid cast token";
    send(client, k403, static_cast<int>(strlen(k403)), 0);
    closesocket(client);
    return;
  }

  const std::string path = target.substr(0, target.find('?'));
  if (path == "/frame.jpg") {
    std::string jpeg;
    if (!CapturePrimaryScreenJpeg(&jpeg, 65)) {
      const char* k500 =
          "HTTP/1.1 500 Internal Server Error\r\nConnection: close\r\n\r\nCapture failed";
      send(client, k500, static_cast<int>(strlen(k500)), 0);
      closesocket(client);
      return;
    }
    std::ostringstream hdr;
    hdr << "HTTP/1.1 200 OK\r\n"
        << "Content-Type: image/jpeg\r\n"
        << "Cache-Control: no-store\r\n"
        << "X-Content-Type-Options: nosniff\r\n"
        << "Content-Length: " << jpeg.size() << "\r\n"
        << "Connection: close\r\n\r\n";
    const std::string h = hdr.str();
    send(client, h.data(), static_cast<int>(h.size()), 0);
    send(client, jpeg.data(), static_cast<int>(jpeg.size()), 0);
    frames_sent_.fetch_add(1);
    closesocket(client);
    return;
  }

  if (path == "/stream") {
    active_viewers_.fetch_add(1);
    const char* kStreamHdr =
        "HTTP/1.1 200 OK\r\n"
        "Content-Type: multipart/x-mixed-replace; boundary=peerlinkframe\r\n"
        "Cache-Control: no-store\r\n"
        "X-Content-Type-Options: nosniff\r\n"
        "Connection: close\r\n\r\n";
    if (send(client, kStreamHdr, static_cast<int>(strlen(kStreamHdr)), 0) <= 0) {
      active_viewers_.fetch_sub(1);
      closesocket(client);
      return;
    }

    std::string jpeg;
    while (running_.load()) {
      if (!CapturePrimaryScreenJpeg(&jpeg, 60)) {
        std::this_thread::sleep_for(std::chrono::milliseconds(100));
        continue;
      }
      std::ostringstream part;
      part << "--peerlinkframe\r\n"
           << "Content-Type: image/jpeg\r\n"
           << "Content-Length: " << jpeg.size() << "\r\n\r\n";
      const std::string ph = part.str();
      if (send(client, ph.data(), static_cast<int>(ph.size()), 0) <= 0 ||
          send(client, jpeg.data(), static_cast<int>(jpeg.size()), 0) <= 0 ||
          send(client, "\r\n", 2, 0) <= 0) {
        break;
      }
      frames_sent_.fetch_add(1);
      std::this_thread::sleep_for(std::chrono::milliseconds(80));
    }
    active_viewers_.fetch_sub(1);
    closesocket(client);
    return;
  }

  // Default viewer HTML page.
  std::ostringstream body;
  body << "<!doctype html><html><head><meta charset='utf-8'>"
       << "<meta name='viewport' content='width=device-width,initial-scale=1'>"
       << "<title>PeerLink Screen Cast</title>"
       << "<style>body{margin:0;background:#0f172a;display:flex;align-items:center;"
       << "justify-content:center;min-height:100vh}img{max-width:100%;max-height:100vh;"
       << "object-fit:contain}</style></head><body>"
       << "<img src='/stream?t=" << expected_token << "' alt='Screen Cast'/>"
       << "</body></html>";
  const std::string html = body.str();
  std::ostringstream hdr;
  hdr << "HTTP/1.1 200 OK\r\n"
      << "Content-Type: text/html; charset=utf-8\r\n"
      << "Cache-Control: no-store\r\n"
      << "X-Content-Type-Options: nosniff\r\n"
      << "Content-Length: " << html.size() << "\r\n"
      << "Connection: close\r\n\r\n";
  const std::string h = hdr.str();
  send(client, h.data(), static_cast<int>(h.size()), 0);
  send(client, html.data(), static_cast<int>(html.size()), 0);
  closesocket(client);
}

flutter::EncodableMap WindowsScreenCastServer::GetStatusEncodable() const {
  std::lock_guard<std::mutex> lock(state_mutex_);
  const bool is_running = running_.load();
  std::string url;
  if (is_running && !lan_ip_.empty() && !token_.empty()) {
    url = "http://" + lan_ip_ + ":" + std::to_string(port_) + "/?t=" + token_;
  }
  flutter::EncodableMap m;
  m[flutter::EncodableValue("running")] = flutter::EncodableValue(is_running);
  m[flutter::EncodableValue("port")] = flutter::EncodableValue(port_);
  m[flutter::EncodableValue("url")] = flutter::EncodableValue(url);
  m[flutter::EncodableValue("activeViewers")] =
      flutter::EncodableValue(active_viewers_.load());
  m[flutter::EncodableValue("framesSent")] =
      flutter::EncodableValue(static_cast<int64_t>(frames_sent_.load()));
  m[flutter::EncodableValue("lastError")] = flutter::EncodableValue(last_error_);
  return m;
}
