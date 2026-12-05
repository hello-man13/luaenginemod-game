param(
  [switch]$Two,
  [string]$Instance,
  [ValidateSet("host", "client")]
  [string]$Role
)

$ErrorActionPreference = "Stop"
$projectRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $projectRoot

$msys2Candidates = @(
  $env:MSYS2_ROOT,
  "C:\msys64",
  (Join-Path $env:LOCALAPPDATA "Programs\MSYS2")
) | Where-Object { $_ }
$msys2Root = $msys2Candidates |
  Where-Object { Test-Path (Join-Path $_ "mingw64\bin\luajit.exe") } |
  Select-Object -First 1

if ($msys2Root) {
  $env:PATH = (Join-Path $msys2Root "mingw64\bin") + ";" + $env:PATH
}
if (-not (Get-Command "luajit.exe" -ErrorAction SilentlyContinue)) {
  throw "No existing LuaJIT installation was found. Nothing was installed. Use Lua3DEngine.exe from the portable ZIP."
}

if ($Two) {
  $powerShell = (Get-Process -Id $PID).Path
  Start-Process $powerShell -ArgumentList @(
    "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "`"$PSCommandPath`"",
    "-Instance", "1", "-Role", "host"
  ) -WorkingDirectory $projectRoot
  Start-Process $powerShell -ArgumentList @(
    "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "`"$PSCommandPath`"",
    "-Instance", "2", "-Role", "client"
  ) -WorkingDirectory $projectRoot
  exit 0
}

if ($Instance) {
  $env:LUA_GAME_INSTANCE = $Instance
}
if ($Role) {
  $env:LUA_GAME_ROLE = $Role
}
if ($Role -eq "client") {
  $env:LUA_GAME_HOST = "127.0.0.1"
}
if (-not $env:LUA_GAME_PORT) {
  $env:LUA_GAME_PORT = "27015"
}

& luajit.exe main.lua
if ($LASTEXITCODE -ne 0) {
  throw "LuaJIT exited with status $LASTEXITCODE."
}
