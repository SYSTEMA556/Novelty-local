#include "clipboard_image.h"

#include <shellapi.h>

#include <cstdint>
#include <cstring>
#include <string>
#include <vector>

#include "utils.h"

namespace {

// Larger data is not a book cover.
constexpr size_t kMaxBytes = 200u * 1024u * 1024u;

std::vector<uint8_t> ReadFormat(UINT format) {
  std::vector<uint8_t> bytes;
  HANDLE data = ::GetClipboardData(format);
  if (data == nullptr) {
    return bytes;
  }
  const size_t size = ::GlobalSize(data);
  if (size == 0 || size > kMaxBytes) {
    return bytes;
  }
  const void* source = ::GlobalLock(data);
  if (source != nullptr) {
    const uint8_t* first = static_cast<const uint8_t*>(source);
    bytes.assign(first, first + size);
    ::GlobalUnlock(data);
  }
  return bytes;
}

// The clipboard holds a bitmap without the header that a .bmp file has.
std::vector<uint8_t> BitmapFile(const std::vector<uint8_t>& dib) {
  BITMAPINFOHEADER info = {};
  if (dib.size() < sizeof(info)) {
    return {};
  }
  std::memcpy(&info, dib.data(), sizeof(info));
  size_t offset = info.biSize;
  if (info.biSize == sizeof(BITMAPINFOHEADER) &&
      info.biCompression == BI_BITFIELDS) {
    offset += 3 * sizeof(DWORD);
  }
  size_t colors = info.biClrUsed;
  if (colors == 0 && info.biBitCount <= 8) {
    colors = static_cast<size_t>(1) << info.biBitCount;
  }
  if (colors > 256) {
    colors = 256;
  }
  offset += colors * sizeof(RGBQUAD);
  if (offset >= dib.size()) {
    return {};
  }
  BITMAPFILEHEADER header = {};
  header.bfType = 0x4D42;  // "BM"
  header.bfSize = static_cast<DWORD>(sizeof(header) + dib.size());
  header.bfOffBits = static_cast<DWORD>(sizeof(header) + offset);
  std::vector<uint8_t> file(sizeof(header) + dib.size());
  std::memcpy(file.data(), &header, sizeof(header));
  std::memcpy(file.data() + sizeof(header), dib.data(), dib.size());
  return file;
}

std::string FirstFile() {
  HDROP drop = static_cast<HDROP>(::GetClipboardData(CF_HDROP));
  if (drop == nullptr) {
    return std::string();
  }
  const UINT length = ::DragQueryFileW(drop, 0, nullptr, 0);
  if (length == 0) {
    return std::string();
  }
  std::wstring path(static_cast<size_t>(length) + 1, L'\0');
  ::DragQueryFileW(drop, 0, path.data(), length + 1);
  return Utf8FromUtf16(path.c_str());
}

}  // namespace

flutter::EncodableValue ReadClipboardImage(HWND window) {
  // Another program may be using the clipboard for a moment.
  bool opened = false;
  for (int i = 0; i < 5 && !opened; i++) {
    opened = ::OpenClipboard(window) != FALSE;
    if (!opened) {
      ::Sleep(20);
    }
  }
  if (!opened) {
    return flutter::EncodableValue();
  }
  std::vector<uint8_t> image = ReadFormat(::RegisterClipboardFormatW(L"PNG"));
  std::string path;
  if (image.empty()) {
    path = FirstFile();
  }
  if (image.empty() && path.empty()) {
    image = BitmapFile(ReadFormat(CF_DIB));
  }
  ::CloseClipboard();
  if (!image.empty()) {
    return flutter::EncodableValue(image);
  }
  if (!path.empty()) {
    return flutter::EncodableValue(path);
  }
  return flutter::EncodableValue();
}
