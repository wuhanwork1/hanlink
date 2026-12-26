#pragma once

// HanLink Windows native screen capture & input bridge.
// Self-contained Win32 GDI + WIC (JPEG) + SendInput implementation.
// Pure C++17, MSVC-compatible, no third-party or ATL/WRL dependencies.

#ifndef NOMINMAX
#define NOMINMAX
#endif

#include <windows.h>
#include <ole2.h>
#include <objbase.h>
#include <oleauto.h>
#include <wincodec.h>

#include <cmath>
#include <cstdint>
#include <map>
#include <memory>
#include <string>
#include <utility>
#include <variant>
#include <vector>

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_call.h>
#include <flutter/method_channel.h>
#include <flutter/method_result.h>
#include <flutter/standard_method_codec.h>

#pragma comment(lib, "windowscodecs.lib")
#pragma comment(lib, "ole32.lib")
#pragma comment(lib, "oleaut32.lib")

namespace hanlink_stream_detail {

// ---------------------------------------------------------------------------
// Argument extraction helpers (safe against missing keys / wrong types)
// ---------------------------------------------------------------------------

inline const flutter::EncodableValue* ArgVal(const flutter::EncodableMap* map,
                                            const std::string& key) {
  if (!map) {
    return nullptr;
  }
  const auto it = map->find(flutter::EncodableValue(key));
  if (it == map->end()) {
    return nullptr;
  }
  return &(it->second);
}

inline const flutter::EncodableMap* GetArgsMap(const flutter::EncodableValue* args) {
  if (!args) {
    return nullptr;
  }
  return std::get_if<flutter::EncodableMap>(args);
}

inline double GetDoubleArg(const flutter::EncodableMap* map,
                           const std::string& key,
                           double defVal = 0.0) {
  const flutter::EncodableValue* v = ArgVal(map, key);
  if (!v) {
    return defVal;
  }
  if (const double* p = std::get_if<double>(v)) {
    return *p;
  }
  if (const int32_t* p = std::get_if<int32_t>(v)) {
    return static_cast<double>(*p);
  }
  if (const int64_t* p = std::get_if<int64_t>(v)) {
    return static_cast<double>(*p);
  }
  if (const bool* p = std::get_if<bool>(v)) {
    return *p ? 1.0 : 0.0;
  }
  return defVal;
}

inline int GetIntArg(const flutter::EncodableMap* map,
                     const std::string& key,
                     int defVal = 0) {
  const flutter::EncodableValue* v = ArgVal(map, key);
  if (!v) {
    return defVal;
  }
  if (const int32_t* p = std::get_if<int32_t>(v)) {
    return static_cast<int>(*p);
  }
  if (const int64_t* p = std::get_if<int64_t>(v)) {
    if (*p > static_cast<int64_t>(INT32_MAX)) {
      return INT32_MAX;
    }
    if (*p < static_cast<int64_t>(INT32_MIN)) {
      return INT32_MIN;
    }
    return static_cast<int>(*p);
  }
  if (const double* p = std::get_if<double>(v)) {
    if (!std::isfinite(*p)) {
      return defVal;
    }
    if (*p > static_cast<double>(INT32_MAX)) {
      return INT32_MAX;
    }
    if (*p < static_cast<double>(INT32_MIN)) {
      return INT32_MIN;
    }
    return static_cast<int>(*p);
  }
  if (const bool* p = std::get_if<bool>(v)) {
    return *p ? 1 : 0;
  }
  return defVal;
}

inline bool GetBoolArg(const flutter::EncodableMap* map,
                       const std::string& key,
                       bool defVal = false) {
  const flutter::EncodableValue* v = ArgVal(map, key);
  if (!v) {
    return defVal;
  }
  if (const bool* p = std::get_if<bool>(v)) {
    return *p;
  }
  if (const int32_t* p = std::get_if<int32_t>(v)) {
    return *p != 0;
  }
  if (const int64_t* p = std::get_if<int64_t>(v)) {
    return *p != 0;
  }
  if (const double* p = std::get_if<double>(v)) {
    return *p != 0.0;
  }
  return defVal;
}

inline std::string GetStringArg(const flutter::EncodableMap* map,
                                const std::string& key,
                                const std::string& defVal = std::string()) {
  const flutter::EncodableValue* v = ArgVal(map, key);
  if (!v) {
    return defVal;
  }
  if (const std::string* p = std::get_if<std::string>(v)) {
    return *p;
  }
  return defVal;
}

// ---------------------------------------------------------------------------
// COM / GDI cleanup helpers
// ---------------------------------------------------------------------------

template <typename T>
inline void SafeRelease(T*& ptr) {
  if (ptr) {
    ptr->Release();
    ptr = nullptr;
  }
}

struct GdiScope {
  HDC screenDc = nullptr;
  HDC memDc = nullptr;
  HGDIOBJ oldObj = nullptr;
  HBITMAP bitmap = nullptr;

  ~GdiScope() {
    if (memDc) {
      if (oldObj) {
        SelectObject(memDc, oldObj);
        oldObj = nullptr;
      }
      DeleteDC(memDc);
      memDc = nullptr;
    }
    if (bitmap) {
      DeleteObject(bitmap);
      bitmap = nullptr;
    }
    if (screenDc) {
      ReleaseDC(NULL, screenDc);
      screenDc = nullptr;
    }
  }
};

// ---------------------------------------------------------------------------
// WIC JPEG encoder factory (cached for process lifetime, released at exit)
// ---------------------------------------------------------------------------

struct WicFactoryHolder {
  IWICImagingFactory* factory = nullptr;

  ~WicFactoryHolder() {
    SafeRelease(factory);
  }

  IWICImagingFactory* Get() {
    if (factory) {
      return factory;
    }
    // Call once per attempt until factory is cached. Ignore S_FALSE (already
    // initialized) and RPC_E_CHANGED_MODE (thread already MTA); WIC factory
    // works in both apartment models.
    const HRESULT coHr = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
    (void)coHr;
    IWICImagingFactory* created = nullptr;
    const HRESULT hr = CoCreateInstance(
        CLSID_WICImagingFactory, nullptr, CLSCTX_INPROC_SERVER,
        IID_PPV_ARGS(&created));
    if (FAILED(hr) || !created) {
      SafeRelease(created);
      return nullptr;
    }
    factory = created;
    return factory;
  }
};

inline IWICImagingFactory* GetWicFactory() {
  static WicFactoryHolder holder;
  return holder.Get();
}

// Captures the full virtual desktop and encodes it to JPEG via WIC.
// On failure returns false and sets errCode ("BAD_SCREEN" or "CAPTURE_FAILED").
inline bool CaptureJpegFrame(int quality, int32_t& outW, int32_t& outH,
                             std::vector<uint8_t>& outJpeg,
                             std::string& errCode, std::string& errMsg) {
  outJpeg.clear();
  if (quality < 10) {
    quality = 10;
  }
  if (quality > 98) {
    quality = 98;
  }

  const int x = GetSystemMetrics(SM_XVIRTUALSCREEN);
  const int y = GetSystemMetrics(SM_YVIRTUALSCREEN);
  const int w = GetSystemMetrics(SM_CXVIRTUALSCREEN);
  const int h = GetSystemMetrics(SM_CYVIRTUALSCREEN);

  if (w <= 0 || h <= 0) {
    errCode = "BAD_SCREEN";
    errMsg = "Invalid screen size";
    return false;
  }

  const int64_t stride64 = static_cast<int64_t>(w) * 4;
  const int64_t bufSize64 = stride64 * static_cast<int64_t>(h);
  if (bufSize64 <= 0 || bufSize64 > 2147483647LL) {
    errCode = "CAPTURE_FAILED";
    errMsg = "Screen buffer size out of range";
    return false;
  }

  IWICImagingFactory* factory = GetWicFactory();
  if (!factory) {
    errCode = "CAPTURE_FAILED";
    errMsg = "Failed to create WIC imaging factory";
    return false;
  }

  GdiScope gdi;
  gdi.screenDc = GetDC(NULL);
  if (!gdi.screenDc) {
    errCode = "CAPTURE_FAILED";
    errMsg = "GetDC(NULL) failed";
    return false;
  }

  gdi.memDc = CreateCompatibleDC(gdi.screenDc);
  if (!gdi.memDc) {
    errCode = "CAPTURE_FAILED";
    errMsg = "CreateCompatibleDC failed";
    return false;
  }

  BITMAPINFO bmi = {};
  bmi.bmiHeader.biSize = static_cast<DWORD>(sizeof(BITMAPINFOHEADER));
  bmi.bmiHeader.biWidth = w;
  bmi.bmiHeader.biHeight = -h;  // Negative height -> top-down DIB
  bmi.bmiHeader.biPlanes = 1;
  bmi.bmiHeader.biBitCount = 32;
  bmi.bmiHeader.biCompression = BI_RGB;
  bmi.bmiHeader.biSizeImage = static_cast<DWORD>(bufSize64);

  void* bits = nullptr;
  gdi.bitmap =
      CreateDIBSection(gdi.memDc, &bmi, DIB_RGB_COLORS, &bits, NULL, 0);
  if (!gdi.bitmap || !bits) {
    errCode = "CAPTURE_FAILED";
    errMsg = "CreateDIBSection failed";
    return false;
  }

  gdi.oldObj = SelectObject(gdi.memDc, gdi.bitmap);

  if (!BitBlt(gdi.memDc, 0, 0, w, h, gdi.screenDc, x, y, SRCCOPY | CAPTUREBLT)) {
    errCode = "CAPTURE_FAILED";
    errMsg = "BitBlt failed";
    return false;
  }

  // Raw COM pointers released on every exit path below.
  IStream* stream = nullptr;
  IWICBitmapEncoder* encoder = nullptr;
  IWICBitmapFrameEncode* frame = nullptr;
  IPropertyBag2* propBag = nullptr;

  bool ok = false;
  do {
    HRESULT hr = CreateStreamOnHGlobal(NULL, TRUE, &stream);
    if (FAILED(hr) || !stream) {
      errMsg = "CreateStreamOnHGlobal failed";
      break;
    }

    hr = factory->CreateEncoder(GUID_ContainerFormatJpeg, nullptr, &encoder);
    if (FAILED(hr) || !encoder) {
      errMsg = "WIC CreateEncoder(JPEG) failed";
      break;
    }

    hr = encoder->Initialize(stream, WICBitmapEncoderNoCache);
    if (FAILED(hr)) {
      errMsg = "WIC encoder Initialize failed";
      break;
    }

    hr = encoder->CreateNewFrame(&frame, &propBag);
    if (FAILED(hr) || !frame) {
      errMsg = "WIC CreateNewFrame failed";
      break;
    }

    PROPBAG2 option = {};
    option.pstrName = const_cast<wchar_t*>(L"ImageQuality");
    VARIANT value;
    VariantInit(&value);
    value.vt = VT_R4;
    value.fltVal = static_cast<float>(quality) / 100.0f;

    if (propBag) {
      (void)propBag->Write(1, &option, &value);
    }
    const HRESULT initHr = frame->Initialize(propBag);
    (void)frame->SetProperties(1, &option, &value);
    VariantClear(&value);

    if (FAILED(initHr)) {
      errMsg = "WIC frame Initialize failed";
      break;
    }

    hr = frame->SetSize(static_cast<UINT>(w), static_cast<UINT>(h));
    if (FAILED(hr)) {
      errMsg = "WIC frame SetSize failed";
      break;
    }

    WICPixelFormatGUID fmt = GUID_WICPixelFormat32bppBGRA;
    HRESULT fmtHr = frame->SetPixelFormat(&fmt);
    if (FAILED(fmtHr)) {
      fmt = GUID_WICPixelFormat32bppBGR;
      fmtHr = frame->SetPixelFormat(&fmt);
    }
    if (FAILED(fmtHr)) {
      fmt = GUID_WICPixelFormat24bppBGR;
      fmtHr = frame->SetPixelFormat(&fmt);
    }
    if (FAILED(fmtHr)) {
      errMsg = "WIC SetPixelFormat failed";
      break;
    }

    UINT stride = static_cast<UINT>(stride64);
    UINT bufferSize = static_cast<UINT>(bufSize64);
    BYTE* pixelData = static_cast<BYTE*>(bits);
    std::vector<uint8_t> bgr24;

    if (IsEqualGUID(fmt, GUID_WICPixelFormat32bppBGRA) ||
        IsEqualGUID(fmt, GUID_WICPixelFormat32bppBGR)) {
      // 32bpp BGRA/BGR top-down: direct WritePixels with stride w*4.
      stride = static_cast<UINT>(w * 4);
      bufferSize = static_cast<UINT>(w * h * 4);
      pixelData = static_cast<BYTE*>(bits);
    } else if (IsEqualGUID(fmt, GUID_WICPixelFormat24bppBGR)) {
      // Fallback if encoder only accepts 24bpp BGR.
      const UINT rowBytes = static_cast<UINT>(w * 3);
      const UINT alignedStride = (rowBytes + 3u) & ~3u;
      const size_t total24 =
          static_cast<size_t>(alignedStride) * static_cast<size_t>(h);
      bgr24.assign(total24, 0u);
      const uint8_t* src = static_cast<const uint8_t*>(bits);
      uint8_t* dst = bgr24.data();
      const size_t srcStride = static_cast<size_t>(stride64);
      for (int row = 0; row < h; ++row) {
        const uint8_t* s = src + static_cast<size_t>(row) * srcStride;
        uint8_t* d = dst + static_cast<size_t>(row) *
                                static_cast<size_t>(alignedStride);
        for (int col = 0; col < w; ++col) {
          d[col * 3] = s[col * 4];
          d[col * 3 + 1] = s[col * 4 + 1];
          d[col * 3 + 2] = s[col * 4 + 2];
        }
      }
      stride = alignedStride;
      bufferSize = static_cast<UINT>(total24);
      pixelData = dst;
    } else {
      errMsg = "WIC encoder negotiated unsupported pixel format";
      break;
    }

    hr = frame->WritePixels(static_cast<UINT>(h), stride, bufferSize, pixelData);
    if (FAILED(hr)) {
      errMsg = "WIC WritePixels failed";
      break;
    }

    hr = frame->Commit();
    if (FAILED(hr)) {
      errMsg = "WIC frame Commit failed";
      break;
    }

    hr = encoder->Commit();
    if (FAILED(hr)) {
      errMsg = "WIC encoder Commit failed";
      break;
    }

    STATSTG stat = {};
    hr = stream->Stat(&stat, STATFLAG_NONAME);
    if (FAILED(hr)) {
      errMsg = "IStream Stat failed";
      break;
    }

    const ULONGLONG cbSize = stat.cbSize.QuadPart;
    if (cbSize == 0 || cbSize > 2147483647ULL) {
      errMsg = "Encoded JPEG size invalid";
      break;
    }

    LARGE_INTEGER zeroPos;
    zeroPos.QuadPart = 0;
    hr = stream->Seek(zeroPos, STREAM_SEEK_SET, nullptr);
    if (FAILED(hr)) {
      errMsg = "IStream Seek failed";
      break;
    }

    outJpeg.resize(static_cast<size_t>(cbSize));
    ULONG bytesRead = 0;
    hr = stream->Read(outJpeg.data(), static_cast<ULONG>(cbSize), &bytesRead);
    if (FAILED(hr) || bytesRead != static_cast<ULONG>(cbSize)) {
      outJpeg.clear();
      errMsg = "IStream Read failed or incomplete";
      break;
    }

    ok = true;
  } while (false);

  SafeRelease(propBag);
  SafeRelease(frame);
  SafeRelease(encoder);
  SafeRelease(stream);

  if (!ok) {
    outJpeg.clear();
    if (errCode.empty()) {
      errCode = "CAPTURE_FAILED";
    }
    if (errMsg.empty()) {
      errMsg = "Screen capture failed";
    }
    return false;
  }

  outW = static_cast<int32_t>(w);
  outH = static_cast<int32_t>(h);
  return true;
}

// ---------------------------------------------------------------------------
// Input injection helpers
// ---------------------------------------------------------------------------

inline DWORD WheelMouseData(double scrollUnits) {
  double raw = scrollUnits * 120.0;
  if (!std::isfinite(raw)) {
    raw = 0.0;
  }
  if (raw > 2147483647.0) {
    raw = 2147483647.0;
  }
  if (raw < -2147483648.0) {
    raw = -2147483648.0;
  }
  return static_cast<DWORD>(static_cast<int>(raw));
}

inline void AppendMouseInput(std::vector<INPUT>* list, DWORD flags,
                             DWORD mouseData) {
  INPUT input = {};
  input.type = INPUT_MOUSE;
  input.mi.dwFlags = flags;
  input.mi.mouseData = mouseData;
  list->push_back(input);
}

inline void AppendKeyInput(std::vector<INPUT>* list, WORD vk, DWORD flags) {
  INPUT input = {};
  input.type = INPUT_KEYBOARD;
  input.ki.wVk = vk;
  input.ki.wScan = 0;
  input.ki.dwFlags = flags;
  list->push_back(input);
}

inline void AppendUnicodeInput(std::vector<INPUT>* list, WORD ch, DWORD flags) {
  INPUT input = {};
  input.type = INPUT_KEYBOARD;
  input.ki.wVk = 0;
  input.ki.wScan = ch;
  input.ki.dwFlags = flags;
  list->push_back(input);
}

inline void SendInputList(std::vector<INPUT>& inputs, size_t batchSize) {
  if (inputs.empty() || batchSize == 0) {
    return;
  }
  size_t offset = 0;
  while (offset < inputs.size()) {
    size_t count = inputs.size() - offset;
    if (count > batchSize) {
      count = batchSize;
    }
    SendInput(static_cast<UINT>(count), inputs.data() + offset,
              static_cast<int>(sizeof(INPUT)));
    offset += count;
  }
}

inline WORD VirtualKeyFromName(const std::string& key) {
  if (key == "Enter") return static_cast<WORD>(VK_RETURN);
  if (key == "Backspace") return static_cast<WORD>(VK_BACK);
  if (key == "Tab") return static_cast<WORD>(VK_TAB);
  if (key == "Escape") return static_cast<WORD>(VK_ESCAPE);
  if (key == "Space") return static_cast<WORD>(VK_SPACE);
  if (key == "ArrowUp") return static_cast<WORD>(VK_UP);
  if (key == "ArrowDown") return static_cast<WORD>(VK_DOWN);
  if (key == "ArrowLeft") return static_cast<WORD>(VK_LEFT);
  if (key == "ArrowRight") return static_cast<WORD>(VK_RIGHT);
  if (key == "Delete") return static_cast<WORD>(VK_DELETE);
  if (key == "Home") return static_cast<WORD>(VK_HOME);
  if (key == "End") return static_cast<WORD>(VK_END);
  if (key == "PageUp") return static_cast<WORD>(VK_PRIOR);
  if (key == "PageDown") return static_cast<WORD>(VK_NEXT);
  if (key == "Win" || key == "Meta") return static_cast<WORD>(VK_LWIN);
  if (key == "Control") return static_cast<WORD>(VK_CONTROL);
  if (key == "Alt") return static_cast<WORD>(VK_MENU);
  if (key == "Shift") return static_cast<WORD>(VK_SHIFT);

  if (key.size() == 2 && key[0] == 'F' && key[1] >= '1' && key[1] <= '9') {
    const int num = key[1] - '0';
    return static_cast<WORD>(VK_F1 + (num - 1));
  }
  if (key.size() == 3 && key[0] == 'F' && key[1] == '1' && key[2] >= '0' &&
      key[2] <= '2') {
    const int num = 10 + (key[2] - '0');
    return static_cast<WORD>(VK_F1 + (num - 1));
  }

  if (key.size() == 1) {
    const SHORT scan = VkKeyScanA(static_cast<CHAR>(key[0]));
    if (scan == -1) {
      return 0;
    }
    return static_cast<WORD>(scan & 0xFF);
  }

  return 0;
}

}  // namespace hanlink_stream_detail

// Exported registration entry point. Call once from FlutterWindow::OnCreate()
// after RegisterPlugins(flutter_controller_->engine()).
inline void HanLinkStream_Register(flutter::BinaryMessenger* messenger) {
  if (!messenger) {
    return;
  }

  // Keep the channel alive for the entire app lifetime.
  static std::shared_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel =
      std::make_shared<flutter::MethodChannel<flutter::EncodableValue>>(
          messenger, "io.hanlink.app/stream",
          &flutter::StandardMethodCodec::GetInstance());

  channel->SetMethodCallHandler(
      [](const flutter::MethodCall<flutter::EncodableValue>& call,
         std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
        using flutter::EncodableMap;
        using flutter::EncodableValue;
        using namespace hanlink_stream_detail;

        const std::string& method = call.method_name();
        const EncodableMap* args = GetArgsMap(call.arguments());

        if (method == "isCaptureSupported") {
          result->Success(EncodableValue(true));
          return;
        }

        if (method == "requestScreenPermission") {
          result->Success(EncodableValue(EncodableMap{
              {EncodableValue("granted"), EncodableValue(true)},
              {EncodableValue("message"), EncodableValue("ok")},
          }));
          return;
        }

        if (method == "openScreenSettings" ||
            method == "openAccessibilitySettings" ||
            method == "isAccessibilityEnabled") {
          result->Success(EncodableValue(true));
          return;
        }

        if (method == "startCapture") {
          (void)GetIntArg(args, "quality", 60);
          (void)GetWicFactory();
          result->Success(EncodableValue(true));
          return;
        }

        if (method == "captureFrame") {
          const int quality = GetIntArg(args, "quality", 60);
          int32_t width = 0;
          int32_t height = 0;
          std::vector<uint8_t> jpegBytes;
          std::string errCode;
          std::string errMsg;
          if (!CaptureJpegFrame(quality, width, height, jpegBytes, errCode,
                                errMsg)) {
            // Two-argument Error() passes nullptr details to ErrorInternal.
            result->Error(errCode, errMsg);
            return;
          }
          EncodableMap out;
          out[EncodableValue("width")] = EncodableValue(width);
          out[EncodableValue("height")] = EncodableValue(height);
          out[EncodableValue("jpeg")] = EncodableValue(jpegBytes);
          result->Success(EncodableValue(out));
          return;
        }

        if (method == "stopCapture") {
          // Nothing per-session to release; WIC factory is cached until exit.
          result->Success(EncodableValue(true));
          return;
        }

        if (method == "mouseMove") {
          double nx = GetDoubleArg(args, "nx", 0.0);
          double ny = GetDoubleArg(args, "ny", 0.0);
          if (!std::isfinite(nx)) nx = 0.0;
          if (!std::isfinite(ny)) ny = 0.0;
          if (nx < 0.0) nx = 0.0;
          if (nx > 1.0) nx = 1.0;
          if (ny < 0.0) ny = 0.0;
          if (ny > 1.0) ny = 1.0;

          const int vx = GetSystemMetrics(SM_XVIRTUALSCREEN);
          const int vy = GetSystemMetrics(SM_YVIRTUALSCREEN);
          const int vw = GetSystemMetrics(SM_CXVIRTUALSCREEN);
          const int vh = GetSystemMetrics(SM_CYVIRTUALSCREEN);
          const int px =
              vx + static_cast<int>(std::round(nx * static_cast<double>(vw)));
          const int py =
              vy + static_cast<int>(std::round(ny * static_cast<double>(vh)));
          SetCursorPos(px, py);
          result->Success(EncodableValue(true));
          return;
        }

        if (method == "mouseButton") {
          const int button = GetIntArg(args, "button", 0);
          const bool down = GetBoolArg(args, "down", false);
          DWORD flags = 0;
          if (button == 1) {
            flags = down ? static_cast<DWORD>(MOUSEEVENTF_RIGHTDOWN)
                         : static_cast<DWORD>(MOUSEEVENTF_RIGHTUP);
          } else if (button == 2) {
            flags = down ? static_cast<DWORD>(MOUSEEVENTF_MIDDLEDOWN)
                         : static_cast<DWORD>(MOUSEEVENTF_MIDDLEUP);
          } else {
            flags = down ? static_cast<DWORD>(MOUSEEVENTF_LEFTDOWN)
                         : static_cast<DWORD>(MOUSEEVENTF_LEFTUP);
          }
          std::vector<INPUT> inputs;
          AppendMouseInput(&inputs, flags, 0);
          SendInputList(inputs, 200);
          result->Success(EncodableValue(true));
          return;
        }

        if (method == "mouseScroll") {
          double dx = GetDoubleArg(args, "dx", 0.0);
          double dy = GetDoubleArg(args, "dy", 0.0);
          if (!std::isfinite(dx)) dx = 0.0;
          if (!std::isfinite(dy)) dy = 0.0;

          if (dy != 0.0) {
            // dy > 0 means scroll DOWN -> negative Windows wheel mouseData.
            std::vector<INPUT> inputs;
            AppendMouseInput(&inputs, MOUSEEVENTF_WHEEL, WheelMouseData(-dy));
            SendInputList(inputs, 200);
          } else if (dx != 0.0) {
            std::vector<INPUT> inputs;
            AppendMouseInput(&inputs, MOUSEEVENTF_HWHEEL, WheelMouseData(dx));
            SendInputList(inputs, 200);
          }
          result->Success(EncodableValue(true));
          return;
        }

        if (method == "keyEvent") {
          const std::string key = GetStringArg(args, "key", "");
          const bool down = GetBoolArg(args, "down", false);
          const bool ctrl = GetBoolArg(args, "ctrl", false);
          const bool alt = GetBoolArg(args, "alt", false);
          const bool shift = GetBoolArg(args, "shift", false);
          const bool meta = GetBoolArg(args, "meta", false);

          const WORD vk = VirtualKeyFromName(key);
          if (vk == 0) {
            result->Success(EncodableValue(false));
            return;
          }

          std::vector<INPUT> inputs;
          inputs.reserve(16);
          if (down) {
            if (ctrl && vk != VK_CONTROL) AppendKeyInput(&inputs, VK_CONTROL, 0);
            if (alt && vk != VK_MENU) AppendKeyInput(&inputs, VK_MENU, 0);
            if (shift && vk != VK_SHIFT) AppendKeyInput(&inputs, VK_SHIFT, 0);
            if (meta && vk != VK_LWIN) AppendKeyInput(&inputs, VK_LWIN, 0);

            AppendKeyInput(&inputs, vk, 0);
            AppendKeyInput(&inputs, vk, KEYEVENTF_KEYUP);

            if (meta && vk != VK_LWIN) {
              AppendKeyInput(&inputs, VK_LWIN, KEYEVENTF_KEYUP);
            }
            if (shift && vk != VK_SHIFT) {
              AppendKeyInput(&inputs, VK_SHIFT, KEYEVENTF_KEYUP);
            }
            if (alt && vk != VK_MENU) {
              AppendKeyInput(&inputs, VK_MENU, KEYEVENTF_KEYUP);
            }
            if (ctrl && vk != VK_CONTROL) {
              AppendKeyInput(&inputs, VK_CONTROL, KEYEVENTF_KEYUP);
            }
          } else {
            // Release of 'key' only; modifier flags are ignored on down=false.
            AppendKeyInput(&inputs, vk, KEYEVENTF_KEYUP);
          }

          SendInputList(inputs, 200);
          result->Success(EncodableValue(true));
          return;
        }

        if (method == "textInput") {
          const std::string text = GetStringArg(args, "text", "");
          if (text.empty()) {
            result->Success(EncodableValue(true));
            return;
          }
          if (text.size() > 1048576u) {
            result->Error("BAD_ARGS", "Text payload too large");
            return;
          }
          const int byteCount = static_cast<int>(text.size());
          UINT codePage = CP_UTF8;
          int wideCount =
              MultiByteToWideChar(CP_UTF8, 0, text.c_str(), byteCount, nullptr, 0);
          if (wideCount <= 0) {
            codePage = CP_ACP;
            wideCount = MultiByteToWideChar(CP_ACP, 0, text.c_str(), byteCount,
                                            nullptr, 0);
          }
          if (wideCount <= 0) {
            result->Success(EncodableValue(true));
            return;
          }

          std::wstring wtext(static_cast<size_t>(wideCount), L'\0');
          const int written = MultiByteToWideChar(
              codePage, 0, text.c_str(), byteCount, &wtext[0], wideCount);
          if (written <= 0) {
            result->Success(EncodableValue(true));
            return;
          }

          std::vector<INPUT> inputs;
          inputs.reserve(static_cast<size_t>(written) * 2);
          for (int i = 0; i < written; ++i) {
            const WORD ch = static_cast<WORD>(wtext[static_cast<size_t>(i)]);
            AppendUnicodeInput(&inputs, ch, KEYEVENTF_UNICODE);
            AppendUnicodeInput(&inputs, ch,
                               KEYEVENTF_UNICODE | KEYEVENTF_KEYUP);
          }
          // Batch at most 200 INPUT entries per SendInput call.
          SendInputList(inputs, 200);
          result->Success(EncodableValue(true));
          return;
        }

        result->NotImplemented();
      });
}
