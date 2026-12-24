#include "flutter_window.h"

#include <flutter/standard_method_codec.h>
#include <shellapi.h>
#include <shlobj.h>
#include <shobjidl.h>

#include <cstdint>
#include <optional>
#include <string>
#include <vector>

#include "flutter/generated_plugin_registrant.h"

namespace {

COLORREF ArgbToColorRef(int64_t argb) {
  const auto r = static_cast<BYTE>((argb >> 16) & 0xFF);
  const auto g = static_cast<BYTE>((argb >> 8) & 0xFF);
  const auto b = static_cast<BYTE>(argb & 0xFF);
  return RGB(r, g, b);
}

bool TryGetInt64(const flutter::EncodableMap& map,
                 const char* key,
                 int64_t* out_value) {
  const auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) {
    return false;
  }
  if (const auto* val32 = std::get_if<int32_t>(&it->second)) {
    *out_value = static_cast<int64_t>(*val32);
    return true;
  }
  if (const auto* val64 = std::get_if<int64_t>(&it->second)) {
    *out_value = *val64;
    return true;
  }
  return false;
}

std::wstring Utf8ToWide(const std::string& utf8) {
  if (utf8.empty()) {
    return L"";
  }
  const int needed = MultiByteToWideChar(
      CP_UTF8, 0, utf8.c_str(), static_cast<int>(utf8.size()), nullptr, 0);
  if (needed <= 0) {
    return L"";
  }
  std::wstring wide(needed, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(), static_cast<int>(utf8.size()),
                      &wide[0], needed);
  return wide;
}

bool TryGetString(const flutter::EncodableMap& map,
                  const char* key,
                  std::string* out_value) {
  const auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) {
    return false;
  }
  if (const auto* val = std::get_if<std::string>(&it->second)) {
    *out_value = *val;
    return true;
  }
  return false;
}

bool TryGetBool(const flutter::EncodableMap& map,
                const char* key,
                bool* out_value) {
  const auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) {
    return false;
  }
  if (const auto* val = std::get_if<bool>(&it->second)) {
    *out_value = *val;
    return true;
  }
  return false;
}

bool UpdateShortcutIcon(const std::wstring& lnk_path,
                        const std::wstring& ico_path) {
  if (lnk_path.empty() || ico_path.empty()) {
    return false;
  }
  if (GetFileAttributesW(lnk_path.c_str()) == INVALID_FILE_ATTRIBUTES) {
    return false;
  }

  IShellLinkW* shell_link = nullptr;
  HRESULT hr = CoCreateInstance(
      CLSID_ShellLink, nullptr, CLSCTX_INPROC_SERVER, IID_IShellLinkW,
      reinterpret_cast<void**>(&shell_link));
  if (FAILED(hr) || !shell_link) {
    return false;
  }

  IPersistFile* persist_file = nullptr;
  hr = shell_link->QueryInterface(
      IID_IPersistFile, reinterpret_cast<void**>(&persist_file));
  bool updated = false;
  if (SUCCEEDED(hr) && persist_file) {
    hr = persist_file->Load(lnk_path.c_str(), STGM_READWRITE);
    if (SUCCEEDED(hr)) {
      if (SUCCEEDED(shell_link->SetIconLocation(ico_path.c_str(), 0)) &&
          SUCCEEDED(persist_file->Save(lnk_path.c_str(), TRUE))) {
        updated = true;
        SHChangeNotify(SHCNE_UPDATEITEM, SHCNF_PATHW | SHCNF_FLUSHNOWAIT,
                       lnk_path.c_str(), nullptr);
      }
    }
    persist_file->Release();
  }
  shell_link->Release();
  return updated;
}

void UpdateAppShortcutsIcons(const std::wstring& ico_path) {
  if (ico_path.empty()) {
    return;
  }

  std::vector<std::wstring> candidates;
  PWSTR known_dir = nullptr;
  if (SUCCEEDED(SHGetKnownFolderPath(FOLDERID_Desktop, 0, nullptr, &known_dir)) &&
      known_dir) {
    candidates.push_back(std::wstring(known_dir) + L"\\NotasApp.lnk");
    CoTaskMemFree(known_dir);
    known_dir = nullptr;
  }
  if (SUCCEEDED(SHGetKnownFolderPath(FOLDERID_Programs, 0, nullptr, &known_dir)) &&
      known_dir) {
    candidates.push_back(std::wstring(known_dir) + L"\\NotasApp\\NotasApp.lnk");
    CoTaskMemFree(known_dir);
    known_dir = nullptr;
  }
  if (SUCCEEDED(SHGetKnownFolderPath(FOLDERID_RoamingAppData, 0, nullptr,
                                     &known_dir)) &&
      known_dir) {
    candidates.push_back(
        std::wstring(known_dir) +
        L"\\Microsoft\\Internet Explorer\\Quick Launch\\User Pinned\\TaskBar\\NotasApp.lnk");
    CoTaskMemFree(known_dir);
    known_dir = nullptr;
  }

  bool any_updated = false;
  for (const auto& lnk : candidates) {
    if (UpdateShortcutIcon(lnk, ico_path)) {
      any_updated = true;
    }
  }
  if (any_updated) {
    SHChangeNotify(SHCNE_ASSOCCHANGED, SHCNF_IDLIST, nullptr, nullptr);
  }
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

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
    flutter_controller_.reset();
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  desktop_window_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "com.example.notas/desktop_window",
          &flutter::StandardMethodCodec::GetInstance());

  desktop_window_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "setWindowIcon") {
          const auto* args =
              std::get_if<flutter::EncodableMap>(call.arguments());
          if (!args) {
            result->Error("INVALID_ARGS", "Expected map arguments");
            return;
          }
          const auto path_it = args->find(flutter::EncodableValue("path"));
          if (path_it == args->end()) {
            result->Error("INVALID_ARGS", "Missing path");
            return;
          }
          const auto* utf8_path = std::get_if<std::string>(&path_it->second);
          if (!utf8_path || utf8_path->empty()) {
            result->Error("INVALID_ARGS", "Invalid path");
            return;
          }
          const int needed = MultiByteToWideChar(
              CP_UTF8, 0, utf8_path->c_str(),
              static_cast<int>(utf8_path->size()), nullptr, 0);
          if (needed <= 0) {
            result->Success(flutter::EncodableValue(false));
            return;
          }
          std::wstring wide_path(needed, L'\0');
          MultiByteToWideChar(CP_UTF8, 0, utf8_path->c_str(),
                              static_cast<int>(utf8_path->size()),
                              &wide_path[0], needed);
          const bool ok = SetWindowIconFromFile(wide_path);
          bool update_shortcuts = false;
          TryGetBool(*args, "updateShortcuts", &update_shortcuts);
          if (ok && update_shortcuts) {
            UpdateAppShortcutsIcons(wide_path);
          }
          result->Success(flutter::EncodableValue(ok));
          return;
        }

        if (call.method_name() == "launchDetachedProcess") {
          const auto* args =
              std::get_if<flutter::EncodableMap>(call.arguments());
          if (!args) {
            result->Error("INVALID_ARGS", "Expected map arguments");
            return;
          }
          std::string executable;
          if (!TryGetString(*args, "executable", &executable) ||
              executable.empty()) {
            result->Error("INVALID_ARGS", "Missing executable");
            return;
          }
          std::string arguments;
          std::string working_dir;
          TryGetString(*args, "arguments", &arguments);
          TryGetString(*args, "workingDirectory", &working_dir);

          const std::wstring wide_exe = Utf8ToWide(executable);
          const std::wstring wide_args = Utf8ToWide(arguments);
          const std::wstring wide_dir = Utf8ToWide(working_dir);
          if (wide_exe.empty()) {
            result->Success(flutter::EncodableValue(false));
            return;
          }

          SHELLEXECUTEINFOW sei = {};
          sei.cbSize = sizeof(sei);
          sei.fMask = SEE_MASK_NOCLOSEPROCESS | SEE_MASK_FLAG_NO_UI;
          sei.lpVerb = L"open";
          sei.lpFile = wide_exe.c_str();
          sei.lpParameters = wide_args.empty() ? nullptr : wide_args.c_str();
          sei.lpDirectory = wide_dir.empty() ? nullptr : wide_dir.c_str();
          sei.nShow = SW_HIDE;

          const BOOL launched = ::ShellExecuteExW(&sei);
          if (sei.hProcess != nullptr) {
            ::CloseHandle(sei.hProcess);
          }
          result->Success(flutter::EncodableValue(launched == TRUE));
          return;
        }

        if (call.method_name() != "setWindowTheme") {
          result->NotImplemented();
          return;
        }
        const auto* args =
            std::get_if<flutter::EncodableMap>(call.arguments());
        if (!args) {
          result->Error("INVALID_ARGS", "Expected map arguments");
          return;
        }

        bool is_dark = true;
        const auto dark_it = args->find(flutter::EncodableValue("isDark"));
        if (dark_it != args->end()) {
          if (const auto* dark_val = std::get_if<bool>(&dark_it->second)) {
            is_dark = *dark_val;
          }
        }

        int64_t caption_argb = is_dark ? 0xFF0A0F18 : 0xFFEBF0F7;
        int64_t text_argb = is_dark ? 0xFFF2F5FA : 0xFF0F172A;
        int64_t border_argb = is_dark ? 0xFF202B3D : 0xFFCBD5E1;
        int64_t backdrop_type = 3;

        TryGetInt64(*args, "captionColor", &caption_argb);
        TryGetInt64(*args, "textColor", &text_argb);
        TryGetInt64(*args, "borderColor", &border_argb);
        TryGetInt64(*args, "backdropType", &backdrop_type);

        ApplyDesktopChrome(is_dark, ArgbToColorRef(caption_argb),
                           ArgbToColorRef(text_argb),
                           ArgbToColorRef(border_argb),
                           static_cast<int>(backdrop_type));
        result->Success(flutter::EncodableValue(true));
      });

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
  if (desktop_window_channel_) {
    desktop_window_channel_->SetMethodCallHandler(nullptr);
    desktop_window_channel_ = nullptr;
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
      if (flutter_controller_ && flutter_controller_->engine()) {
        flutter_controller_->engine()->ReloadSystemFonts();
      }
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
