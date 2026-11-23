#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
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
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  // La fenêtre naît à la taille de la ZONE DE TRAVAIL de l'écran (le poste se lance « maximisé », décision du 02/11/2026) : pas de saut de taille visible au démarrage.
  Win32Window::Point origin(0, 0);
  Win32Window::Size size(1280, 720);
  {
    POINT depart = {10, 10};
    HMONITOR ecran = MonitorFromPoint(depart, MONITOR_DEFAULTTONEAREST);
    MONITORINFO info = {sizeof(MONITORINFO)};
    if (GetMonitorInfo(ecran, &info)) {
      const double echelle = FlutterDesktopGetDpiForMonitor(ecran) / 96.0;
      origin = Win32Window::Point(static_cast<unsigned int>(info.rcWork.left / echelle), static_cast<unsigned int>(info.rcWork.top / echelle));
      size = Win32Window::Size(static_cast<unsigned int>((info.rcWork.right - info.rcWork.left) / echelle),
                               static_cast<unsigned int>((info.rcWork.bottom - info.rcWork.top) / echelle));
    }
  }
  if (!window.Create(L"sigh_poste", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
