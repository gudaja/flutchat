#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <shlobj.h>

#include <cstdlib>
#include <cwchar>

#include "app_links/app_links_plugin_c_api.h"
#include "flutter_window.h"
#include "utils.h"

namespace {

// Jedna uruchomiona kopia. Wersja debug pozwala na wiele kopii (uruchomienia
// deweloperskie i testowe); FLUTCHAT_SINGLE_INSTANCE=1 włącza, =0 wyłącza to
// zachowanie w każdej wersji.
bool SingleInstance() {
  wchar_t value[8] = {};
  const DWORD length =
      ::GetEnvironmentVariableW(L"FLUTCHAT_SINGLE_INSTANCE", value, 8);
  if (length > 0 && length < 8) return std::wcscmp(value, L"0") != 0;
#ifdef _DEBUG
  return false;
#else
  return true;
#endif
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Druga kopia prosi pierwszą o pokazanie okna (także schowanego do
  // zasobnika) i kończy pracę. Mutex zwalnia system przy końcu procesu.
  if (SingleInstance()) {
    ::CreateMutexW(nullptr, TRUE, L"Local\\io.github.gudaja.flutchat");
    if (::GetLastError() == ERROR_ALREADY_EXISTS) {
      // Link z wiersza poleceń (rocketchat://…) idzie do pierwszej kopii (app_links,
      // WM_COPYDATA); bez linku funkcja nic nie robi.
      SendAppLinkToInstance();
      ::AllowSetForegroundWindow(ASFW_ANY);
      ::PostMessageW(HWND_BROADCAST, FlutterWindow::ActivateMessage(), 0, 0);
      return EXIT_SUCCESS;
    }
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  // Autostart uruchamia aplikację w System32, a skrót w katalogu programu, i tam
  // otwierałoby się pierwsze okno wyboru albo zapisu pliku.
  wchar_t* profile = nullptr;
  if (SUCCEEDED(::SHGetKnownFolderPath(FOLDERID_Profile, 0, nullptr, &profile))) {
    ::SetCurrentDirectoryW(profile);
  }
  ::CoTaskMemFree(profile);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"flutchat", origin, size)) {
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
