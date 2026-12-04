#ifndef RUNNER_DESKTOP_SHELL_H_
#define RUNNER_DESKTOP_SHELL_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <memory>
#include <optional>
#include <string>

// The app beyond its window (app.md, section 4.8): an icon in the
// notification area with the unread count and a menu, the launch at login,
// a window that closes to that icon, the wake from sleep, and the
// `cladonia://` links. It answers the same channel as the Mac's DesktopShell.
class DesktopShell {
 public:
  // Posted to the window by the menu's Quit.
  static constexpr UINT kQuitMessage = WM_APP + 2;

  DesktopShell(HWND window, flutter::BinaryMessenger* messenger);
  ~DesktopShell();

  // A value when the shell handled the window's message.
  std::optional<LRESULT> HandleMessage(UINT message, WPARAM wparam,
                                       LPARAM lparam);

 private:
  void OpenWindow();
  void ShowMenu();
  void ShowIcon(DWORD action);
  void ShowUnread(int count, const std::wstring& label);
  void HandleCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  HWND window_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  HICON icon_;
  HICON unread_icon_;
  int unread_ = 0;
  std::wstring tooltip_ = L"Cladonia";
  std::wstring open_text_ = L"Open Cladonia";
  std::wstring login_text_ = L"Open at login";
  std::wstring quit_text_ = L"Quit Cladonia";
  // Explorer sends it when it starts again, without the icons it showed.
  UINT taskbar_created_;
};

#endif  // RUNNER_DESKTOP_SHELL_H_
