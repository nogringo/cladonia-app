#include "desktop_shell.h"

#include <flutter/standard_method_codec.h>
#include <shellapi.h>

#include <variant>

#include "resource.h"

namespace {

constexpr UINT kTrayMessage = WM_APP + 1;
constexpr UINT kIconId = 1;

constexpr UINT kOpenCommand = 1;
constexpr UINT kLoginCommand = 2;
constexpr UINT kQuitCommand = 3;

constexpr wchar_t kRunKey[] =
    L"Software\\Microsoft\\Windows\\CurrentVersion\\Run";
constexpr wchar_t kRunValue[] = L"Cladonia";

std::wstring Utf16FromUtf8(const std::string& text) {
  if (text.empty()) {
    return std::wstring();
  }
  int size = static_cast<int>(text.size());
  int length =
      MultiByteToWideChar(CP_UTF8, 0, text.data(), size, nullptr, 0);
  std::wstring result(length, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, text.data(), size, result.data(), length);
  return result;
}

HICON LoadTrayIcon(int id) {
  return static_cast<HICON>(LoadImageW(
      GetModuleHandle(nullptr), MAKEINTRESOURCEW(id), IMAGE_ICON,
      GetSystemMetrics(SM_CXSMICON), GetSystemMetrics(SM_CYSMICON),
      LR_DEFAULTCOLOR));
}

// At login, the app starts in the notification area, without its window.
std::wstring LoginCommand() {
  wchar_t path[MAX_PATH];
  DWORD length = GetModuleFileNameW(nullptr, path, MAX_PATH);
  return L"\"" + std::wstring(path, length) + L"\" --autostart";
}

// Only when the system starts this copy of the app: the folder may have moved
// since.
bool LoginItemEnabled() {
  wchar_t value[MAX_PATH + 32];
  DWORD size = sizeof(value);
  if (RegGetValueW(HKEY_CURRENT_USER, kRunKey, kRunValue, RRF_RT_REG_SZ,
                   nullptr, value, &size) != ERROR_SUCCESS) {
    return false;
  }
  return LoginCommand() == value;
}

// The website's pairing links open this copy of the app, wherever its folder
// is now.
void RegisterLinkScheme() {
  wchar_t path[MAX_PATH];
  DWORD length = GetModuleFileNameW(nullptr, path, MAX_PATH);
  std::wstring executable(path, length);
  auto set = [](const wchar_t* key, const wchar_t* name,
                const std::wstring& value) {
    RegSetKeyValueW(HKEY_CURRENT_USER, key, name, REG_SZ, value.c_str(),
                    static_cast<DWORD>((value.size() + 1) * sizeof(wchar_t)));
  };
  set(L"Software\\Classes\\cladonia", nullptr, L"URL:Cladonia");
  set(L"Software\\Classes\\cladonia", L"URL Protocol", L"");
  set(L"Software\\Classes\\cladonia\\DefaultIcon", nullptr,
      executable + L",0");
  set(L"Software\\Classes\\cladonia\\shell\\open\\command", nullptr,
      L"\"" + executable + L"\" \"%1\"");
}

bool SetLoginItem(bool enabled) {
  if (enabled) {
    std::wstring command = LoginCommand();
    RegSetKeyValueW(HKEY_CURRENT_USER, kRunKey, kRunValue, REG_SZ,
                    command.c_str(),
                    static_cast<DWORD>((command.size() + 1) * sizeof(wchar_t)));
  } else {
    RegDeleteKeyValueW(HKEY_CURRENT_USER, kRunKey, kRunValue);
  }
  return LoginItemEnabled();
}

const flutter::EncodableValue* Lookup(const flutter::EncodableValue* arguments,
                                      const char* key) {
  const auto* map = std::get_if<flutter::EncodableMap>(arguments);
  if (map == nullptr) {
    return nullptr;
  }
  auto entry = map->find(flutter::EncodableValue(key));
  return entry == map->end() ? nullptr : &entry->second;
}

std::optional<std::wstring> TextOf(const flutter::EncodableValue* arguments,
                                   const char* key) {
  if (const auto* text = std::get_if<std::string>(Lookup(arguments, key))) {
    return Utf16FromUtf8(*text);
  }
  return std::nullopt;
}

}  // namespace

DesktopShell::DesktopShell(HWND window, flutter::BinaryMessenger* messenger)
    : window_(window),
      channel_(std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          messenger, "cladonia/desktop",
          &flutter::StandardMethodCodec::GetInstance())),
      icon_(LoadTrayIcon(IDI_APP_ICON)),
      unread_icon_(LoadTrayIcon(IDI_UNREAD_ICON)),
      taskbar_created_(RegisterWindowMessageW(L"TaskbarCreated")) {
  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) { HandleCall(call, std::move(result)); });
  ShowIcon(NIM_ADD);
  RegisterLinkScheme();
}

DesktopShell::~DesktopShell() {
  channel_->SetMethodCallHandler(nullptr);
  ShowIcon(NIM_DELETE);
  DestroyIcon(icon_);
  DestroyIcon(unread_icon_);
}

std::optional<LRESULT> DesktopShell::HandleMessage(UINT message, WPARAM wparam,
                                                   LPARAM lparam) {
  if (message == taskbar_created_) {
    ShowIcon(NIM_ADD);
    return 0;
  }
  switch (message) {
    case kTrayMessage:
      switch (LOWORD(lparam)) {
        case WM_LBUTTONUP:
          OpenWindow();
          break;
        case WM_RBUTTONUP:
          ShowMenu();
          break;
      }
      return 0;
    // The app, and its connection, stay in the notification area.
    case WM_CLOSE:
      ::ShowWindow(window_, SW_HIDE);
      return 0;
    case WM_POWERBROADCAST:
      if (wparam == PBT_APMRESUMEAUTOMATIC) {
        channel_->InvokeMethod("woke", nullptr);
      }
      break;
  }
  return std::nullopt;
}

void DesktopShell::OpenWindow() {
  ::ShowWindow(window_, IsIconic(window_) ? SW_RESTORE : SW_SHOW);
  SetForegroundWindow(window_);
}

void DesktopShell::ShowMenu() {
  HMENU menu = CreatePopupMenu();
  AppendMenuW(menu, MF_STRING, kOpenCommand, open_text_.c_str());
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  AppendMenuW(menu,
              MF_STRING | (LoginItemEnabled() ? MF_CHECKED : MF_UNCHECKED),
              kLoginCommand, login_text_.c_str());
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  AppendMenuW(menu, MF_STRING, kQuitCommand, quit_text_.c_str());
  SetMenuDefaultItem(menu, kOpenCommand, FALSE);
  POINT point;
  GetCursorPos(&point);
  // Without it, the menu stays open when the user clicks elsewhere.
  SetForegroundWindow(window_);
  UINT command = static_cast<UINT>(
      TrackPopupMenu(menu, TPM_RETURNCMD | TPM_NONOTIFY | TPM_RIGHTBUTTON,
                     point.x, point.y, 0, window_, nullptr));
  PostMessageW(window_, WM_NULL, 0, 0);
  DestroyMenu(menu);
  switch (command) {
    case kOpenCommand:
      OpenWindow();
      break;
    case kLoginCommand:
      SetLoginItem(!LoginItemEnabled());
      break;
    case kQuitCommand:
      // Handled by the window, which destroys this shell with it.
      PostMessageW(window_, kQuitMessage, 0, 0);
      break;
  }
}

void DesktopShell::ShowIcon(DWORD action) {
  NOTIFYICONDATAW data = {};
  data.cbSize = sizeof(data);
  data.hWnd = window_;
  data.uID = kIconId;
  if (action != NIM_DELETE) {
    data.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP;
    data.uCallbackMessage = kTrayMessage;
    data.hIcon = unread_ > 0 ? unread_icon_ : icon_;
    wcsncpy_s(data.szTip, tooltip_.c_str(), _TRUNCATE);
  }
  Shell_NotifyIconW(action, &data);
}

// An icon in the notification area shows no text: a badge says that
// notifications wait, and the tooltip how many.
void DesktopShell::ShowUnread(int count, const std::wstring& label) {
  unread_ = count;
  tooltip_ = label;
  ShowIcon(NIM_MODIFY);
}

void DesktopShell::HandleCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& method = call.method_name();
  const flutter::EncodableValue* arguments = call.arguments();
  if (method == "texts") {
    open_text_ = TextOf(arguments, "open").value_or(open_text_);
    login_text_ = TextOf(arguments, "openAtLogin").value_or(login_text_);
    quit_text_ = TextOf(arguments, "quit").value_or(quit_text_);
    result->Success();
  } else if (method == "unread") {
    int count = 0;
    if (const auto* value = std::get_if<int32_t>(Lookup(arguments, "count"))) {
      count = *value;
    }
    ShowUnread(count, TextOf(arguments, "label").value_or(L"Cladonia"));
    result->Success();
  } else if (method == "showWindow") {
    OpenWindow();
    result->Success();
  } else if (method == "loginItem") {
    result->Success(flutter::EncodableValue(LoginItemEnabled()));
  } else if (method == "setLoginItem") {
    const auto* enabled = std::get_if<bool>(arguments);
    result->Success(
        flutter::EncodableValue(SetLoginItem(enabled != nullptr && *enabled)));
  } else {
    result->NotImplemented();
  }
}
