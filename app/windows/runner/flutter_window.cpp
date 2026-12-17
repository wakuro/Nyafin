#include "flutter_window.h"

#include <optional>
#include <variant>
#include <vector>

#include "flutter/generated_plugin_registrant.h"

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::SetFullScreen(bool enabled) {
  if (enabled == full_screen_) return true;
  HWND window = GetHandle();
  if (enabled) {
    MONITORINFO monitor{};
    monitor.cbSize = sizeof(monitor);
    placement_.length = sizeof(placement_);
    if (!GetWindowPlacement(window, &placement_) ||
        !GetMonitorInfo(MonitorFromWindow(window, MONITOR_DEFAULTTONEAREST),
                        &monitor)) return false;
    window_style_ = GetWindowLongPtr(window, GWL_STYLE);
    SetWindowLongPtr(window, GWL_STYLE, window_style_ & ~WS_OVERLAPPEDWINDOW);
    const RECT& rect = monitor.rcMonitor;
    if (!SetWindowPos(window, HWND_TOP, rect.left, rect.top,
                      rect.right - rect.left, rect.bottom - rect.top,
                      SWP_FRAMECHANGED | SWP_NOOWNERZORDER)) {
      SetWindowLongPtr(window, GWL_STYLE, window_style_);
      return false;
    }
  } else {
    SetWindowLongPtr(window, GWL_STYLE, window_style_);
    SetWindowPlacement(window, &placement_);
    SetWindowPos(window, nullptr, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_FRAMECHANGED);
  }
  full_screen_ = enabled;
  return true;
}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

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
  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "anima/window",
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    if (call.method_name() == "isFullScreen") {
      result->Success(flutter::EncodableValue(full_screen_));
      return;
    }
    if (call.method_name() == "setFullScreen") {
      const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
      if (args) {
        const auto it = args->find(flutter::EncodableValue("fullScreen"));
        if (it != args->end()) {
          const auto* enabled = std::get_if<bool>(&it->second);
          if (enabled && SetFullScreen(*enabled)) {
            result->Success();
            return;
          }
        }
      }
      result->Error("full_screen_failed");
      return;
    }
    if (call.method_name() != "setAppIcon") {
      result->NotImplemented();
      return;
    }
    const auto* png = std::get_if<std::vector<uint8_t>>(call.arguments());
    if (!png || png->empty() || png->size() > 1024 * 1024) {
      result->Error("bad_icon");
      return;
    }
    // RT_ICON accepts a PNG resource. Only release handles we created.
    auto bytes = *png;
    HICON next = CreateIconFromResourceEx(bytes.data(),
        static_cast<DWORD>(bytes.size()), TRUE, 0x00030000, 0, 0, LR_DEFAULTCOLOR);
    if (!next) {
      result->Error("bad_icon");
      return;
    }
    SendMessage(GetHandle(), WM_SETICON, ICON_BIG, reinterpret_cast<LPARAM>(next));
    SendMessage(GetHandle(), WM_SETICON, ICON_SMALL, reinterpret_cast<LPARAM>(next));
    if (icon_) DestroyIcon(icon_);
    icon_ = next;
    result->Success();
  });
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
  channel_.reset();
  if (icon_) {
    DestroyIcon(icon_);
    icon_ = nullptr;
  }
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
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
