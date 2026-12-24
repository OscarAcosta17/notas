#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <flutter_windows.h>
#include <windows.h>

#include "flutter_window.h"
#include "utils.h"

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  const HRESULT com_hr = ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  RECT work_area{};
  ::SystemParametersInfo(SPI_GETWORKAREA, 0, &work_area, 0);
  const int work_w = work_area.right - work_area.left;
  const int work_h = work_area.bottom - work_area.top;

  const HMONITOR monitor =
      ::MonitorFromPoint(POINT{work_area.left, work_area.top},
                         MONITOR_DEFAULTTOPRIMARY);
  const UINT dpi = FlutterDesktopGetDpiForMonitor(monitor);
  const double scale_factor = dpi > 0 ? (dpi / 96.0) : 1.0;

  const int logical_work_w =
      work_w > 0 ? static_cast<int>(work_w / scale_factor) : 1440;
  const int logical_work_h =
      work_h > 0 ? static_cast<int>(work_h / scale_factor) : 900;
  const int logical_left =
      static_cast<int>(work_area.left / scale_factor);
  const int logical_top =
      static_cast<int>(work_area.top / scale_factor);

  const int target_w = (logical_work_w - 40) < 1340
                           ? ((logical_work_w - 40) > 920 ? (logical_work_w - 40) : 920)
                           : 1340;
  const int target_h = (logical_work_h - 40) < 820
                           ? ((logical_work_h - 40) > 620 ? (logical_work_h - 40) : 620)
                           : 820;

  const int origin_x = logical_left + ((logical_work_w - target_w) > 0
                                           ? (logical_work_w - target_w) / 2
                                           : 0);
  const int origin_y = logical_top + ((logical_work_h - target_h) > 0
                                          ? (logical_work_h - target_h) / 2
                                          : 0);

  Win32Window::Point origin(static_cast<unsigned int>(origin_x > 0 ? origin_x : 0),
                            static_cast<unsigned int>(origin_y > 0 ? origin_y : 0));
  Win32Window::Size size(static_cast<unsigned int>(target_w),
                         static_cast<unsigned int>(target_h));
  if (!window.Create(L"NotasApp - Gesti\u00F3n Universitaria", origin, size)) {
    if (SUCCEEDED(com_hr)) {
      ::CoUninitialize();
    }
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  if (SUCCEEDED(com_hr)) {
    ::CoUninitialize();
  }
  return EXIT_SUCCESS;
}
