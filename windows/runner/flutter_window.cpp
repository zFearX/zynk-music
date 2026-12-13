#include "flutter_window.h"

#include <cwchar>
#include <optional>

#include "flutter/generated_plugin_registrant.h"
#include "resource.h"

namespace {
constexpr UINT kTrayIconId = 1;
constexpr UINT kWmTrayIcon = WM_APP + 101;
constexpr UINT kWmRestoreWindow = WM_APP + 102;
constexpr UINT kMenuOpenId = 3001;
constexpr UINT kMenuExitId = 3002;
}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {
  RemoveTrayIcon();
}

void FlutterWindow::InitTrayIcon() {
  HWND hwnd = GetHandle();
  if (!hwnd || tray_icon_added_) return;

  ZeroMemory(&tray_icon_data_, sizeof(tray_icon_data_));
  tray_icon_data_.cbSize = sizeof(NOTIFYICONDATAW);
  tray_icon_data_.hWnd = hwnd;
  tray_icon_data_.uID = kTrayIconId;
  tray_icon_data_.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP;
  tray_icon_data_.uCallbackMessage = kWmTrayIcon;
  tray_icon_data_.hIcon = static_cast<HICON>(::LoadImageW(
      ::GetModuleHandleW(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON), IMAGE_ICON,
      ::GetSystemMetrics(SM_CXSMICON), ::GetSystemMetrics(SM_CYSMICON),
      LR_DEFAULTCOLOR));
  if (!tray_icon_data_.hIcon) {
    tray_icon_data_.hIcon =
        ::LoadIconW(::GetModuleHandleW(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON));
  }
  wcsncpy_s(tray_icon_data_.szTip, L"Zynk Music", _TRUNCATE);

  tray_icon_added_ = ::Shell_NotifyIconW(NIM_ADD, &tray_icon_data_) == TRUE;
}

void FlutterWindow::RemoveTrayIcon() {
  if (!tray_icon_added_) return;
  ::Shell_NotifyIconW(NIM_DELETE, &tray_icon_data_);
  if (tray_icon_data_.hIcon) {
    ::DestroyIcon(tray_icon_data_.hIcon);
    tray_icon_data_.hIcon = nullptr;
  }
  tray_icon_added_ = false;
}

void FlutterWindow::ShowTrayMinimizedHint() {
  if (!tray_icon_added_ || tray_hint_shown_) return;
  tray_hint_shown_ = true;

  NOTIFYICONDATAW hint = tray_icon_data_;
  hint.uFlags = NIF_INFO;
  hint.dwInfoFlags = NIIF_INFO | NIIF_NOSOUND;
  wcsncpy_s(hint.szInfoTitle, L"Zynk Music continua tocando", _TRUNCATE);
  wcsncpy_s(
      hint.szInfo,
      L"Minimizado na bandeja do sistema. Clique com o bot\u00E3o direito no \u00EDcone para sair.",
      _TRUNCATE);
  ::Shell_NotifyIconW(NIM_MODIFY, &hint);
}

void FlutterWindow::RestoreFromTray() {
  HWND hwnd = GetHandle();
  if (!hwnd) return;
  ::ShowWindow(hwnd, SW_SHOW);
  if (::IsIconic(hwnd)) {
    ::ShowWindow(hwnd, SW_RESTORE);
  }
  ::SetForegroundWindow(hwnd);
}

void FlutterWindow::ShowTrayContextMenu() {
  HWND hwnd = GetHandle();
  if (!hwnd) return;

  HMENU menu = ::CreatePopupMenu();
  if (!menu) return;

  ::AppendMenuW(menu, MF_STRING, kMenuOpenId, L"Abrir Zynk Music");
  ::AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  ::AppendMenuW(menu, MF_STRING, kMenuExitId, L"Sair do Zynk Music");
  ::SetMenuDefaultItem(menu, kMenuOpenId, FALSE);

  POINT pt;
  ::GetCursorPos(&pt);
  // Required by Win32 so clicking outside closes the tray popup menu cleanly.
  ::SetForegroundWindow(hwnd);
  ::TrackPopupMenu(menu, TPM_RIGHTBUTTON | TPM_BOTTOMALIGN | TPM_LEFTALIGN,
                   pt.x, pt.y, 0, hwnd, nullptr);
  ::PostMessageW(hwnd, WM_NULL, 0, 0);
  ::DestroyMenu(menu);
}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  taskbar_created_msg_ = ::RegisterWindowMessageW(L"TaskbarCreated");
  InitTrayIcon();

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  RemoveTrayIcon();

  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Minimize to Windows system tray on window close (X / Alt+F4) so music keeps
  // playing uninterrupted until the user explicitly chooses "Sair" in the tray.
  if (message == WM_CLOSE && !allow_real_close_) {
    if (!tray_icon_added_) {
      InitTrayIcon();
    }
    ::ShowWindow(hwnd, SW_HIDE);
    ShowTrayMinimizedHint();
    return 0;
  }

  if (message == WM_QUERYENDSESSION || message == WM_ENDSESSION) {
    allow_real_close_ = true;
    RemoveTrayIcon();
  }

  if (taskbar_created_msg_ != 0 && message == taskbar_created_msg_) {
    tray_icon_added_ = false;
    InitTrayIcon();
    return 0;
  }

  if (message == kWmRestoreWindow) {
    RestoreFromTray();
    return 0;
  }

  if (message == kWmTrayIcon) {
    const UINT trayEvent = LOWORD(lparam);
    if (trayEvent == WM_LBUTTONUP || trayEvent == WM_LBUTTONDBLCLK) {
      RestoreFromTray();
      return 0;
    }
    if (trayEvent == WM_RBUTTONUP || trayEvent == WM_CONTEXTMENU) {
      ShowTrayContextMenu();
      return 0;
    }
    return 0;
  }

  if (message == WM_COMMAND) {
    const UINT cmd = LOWORD(wparam);
    if (cmd == kMenuOpenId) {
      RestoreFromTray();
      return 0;
    }
    if (cmd == kMenuExitId) {
      allow_real_close_ = true;
      RemoveTrayIcon();
      ::DestroyWindow(hwnd);
      return 0;
    }
  }

  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
