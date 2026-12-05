#define WIN32_LEAN_AND_MEAN
#include <windows.h>

#include <string>
#include <vector>

namespace {

std::wstring executableDirectory() {
  std::vector<wchar_t> path(32768);
  const DWORD length = GetModuleFileNameW(nullptr, path.data(),
                                          static_cast<DWORD>(path.size()));
  if (length == 0 || length >= path.size()) {
    return L"";
  }

  std::wstring result(path.data(), length);
  const std::size_t separator = result.find_last_of(L"\\/");
  return separator == std::wstring::npos ? L"" : result.substr(0, separator);
}

bool runGame(const std::wstring& directory, DWORD* exitCode) {
  const std::wstring runtime = directory + L"\\runtime\\bin";
  const std::wstring interpreter = runtime + L"\\luajit.exe";
  const DWORD pathLength = GetEnvironmentVariableW(L"PATH", nullptr, 0);
  std::vector<wchar_t> oldPath(pathLength > 0 ? pathLength : 1);
  if (pathLength > 0) {
    GetEnvironmentVariableW(L"PATH", oldPath.data(), pathLength);
  }

  const std::wstring newPath = runtime + L";" + oldPath.data();
  if (!SetEnvironmentVariableW(L"PATH", newPath.c_str()) ||
      !SetEnvironmentVariableW(L"LUA_GAME_ROLE", nullptr) ||
      !SetEnvironmentVariableW(L"LUA_GAME_HOST", nullptr) ||
      !SetEnvironmentVariableW(L"LUA_GAME_PORT", nullptr) ||
      !SetEnvironmentVariableW(L"LUA_GAME_INSTANCE", nullptr) ||
      !SetCurrentDirectoryW(directory.c_str())) {
    return false;
  }

  std::wstring commandLine = L"\"" + interpreter + L"\" main.lua";
  STARTUPINFOW startup{};
  startup.cb = sizeof(startup);
  PROCESS_INFORMATION process{};
  if (!CreateProcessW(interpreter.c_str(), commandLine.data(), nullptr, nullptr,
                      FALSE, CREATE_NO_WINDOW, nullptr, directory.c_str(),
                      &startup, &process)) {
    return false;
  }

  if (WaitForSingleObject(process.hProcess, INFINITE) != WAIT_OBJECT_0) {
    CloseHandle(process.hThread);
    CloseHandle(process.hProcess);
    return false;
  }
  const BOOL gotExitCode = GetExitCodeProcess(process.hProcess, exitCode);
  CloseHandle(process.hThread);
  CloseHandle(process.hProcess);
  return gotExitCode != FALSE;
}

}  // namespace

int WINAPI wWinMain(HINSTANCE, HINSTANCE, PWSTR, int) {
  const std::wstring directory = executableDirectory();
  if (directory.empty()) {
    MessageBoxW(nullptr, L"Could not locate the game folder.", L"Lua 3D Engine",
                MB_OK | MB_ICONERROR);
    return 1;
  }

  DWORD exitCode = 1;
  if (!runGame(directory, &exitCode)) {
    MessageBoxW(nullptr,
                L"The portable LuaJIT runtime could not start. Extract the "
                L"entire ZIP folder and try again.",
                L"Lua 3D Engine", MB_OK | MB_ICONERROR);
    return 1;
  }
  if (exitCode != 0) {
    MessageBoxW(nullptr, L"The game stopped with an error. Check that the "
                          L"portable ZIP was extracted completely.",
                L"Lua 3D Engine", MB_OK | MB_ICONERROR);
  }
  return static_cast<int>(exitCode);
}
