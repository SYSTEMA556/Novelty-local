#ifndef RUNNER_CLIPBOARD_IMAGE_H_
#define RUNNER_CLIPBOARD_IMAGE_H_

#include <flutter/encodable_value.h>
#include <windows.h>

// Reads the image that the user copied (added in this fork).
//
// Returns the bytes of an image file (PNG or BMP), the path of a copied file
// as a string, or null when the clipboard has neither.
flutter::EncodableValue ReadClipboardImage(HWND window);

#endif  // RUNNER_CLIPBOARD_IMAGE_H_
