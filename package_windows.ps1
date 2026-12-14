$ErrorActionPreference = "Stop"

$projectRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$msys2Candidates = @(
  $env:MSYS2_ROOT,
  "C:\msys64",
  (Join-Path $env:LOCALAPPDATA "Programs\MSYS2")
) | Where-Object { $_ }
$msys2Root = $msys2Candidates |
  Where-Object { Test-Path (Join-Path $_ "mingw64\bin\luajit.exe") } |
  Select-Object -First 1

if (-not $msys2Root) {
  throw "Build PC needs an existing MSYS2 MinGW64 LuaJIT/SDL runtime. No installation is performed."
}

$bin = Join-Path $msys2Root "mingw64\bin"
$requiredFiles = @(
  "luajit.exe",
  "g++.exe",
  "SDL2.dll",
  "SDL2_image.dll",
  "SDL2_mixer.dll"
)
foreach ($file in $requiredFiles) {
  if (-not (Test-Path (Join-Path $bin $file))) {
    throw "Required existing build/runtime file is missing: $file"
  }
}

$outputDirectory = Join-Path $projectRoot "dist"
$zipPath = Join-Path $outputDirectory "Lua3DEngine-Windows-x64.zip"
$stage = Join-Path ([System.IO.Path]::GetTempPath()) (
  "Lua3DEngine-Windows-" + [guid]::NewGuid().ToString("N")
)
$runtimeBin = Join-Path $stage "runtime\bin"
$launcher = Join-Path $stage "Lua3DEngine.exe"

try {
  New-Item -ItemType Directory -Path $runtimeBin -Force | Out-Null
  New-Item -ItemType Directory -Path $outputDirectory -Force | Out-Null

  Copy-Item (Join-Path $bin "luajit.exe") $runtimeBin
  Get-ChildItem -Path $bin -Filter "*.dll" -File |
    Copy-Item -Destination $runtimeBin
  Copy-Item (Join-Path $projectRoot "main.lua") $stage
  Copy-Item (Join-Path $projectRoot "CREDITS.txt") $stage
  Copy-Item (Join-Path $projectRoot "weapon") $stage -Recurse
  # C# depth buffer ("auto layering"); the game loads it with the .NET
  # Framework that comes with Windows, or draws the old way without it.
  $depthDll = Join-Path $projectRoot "csharp\DepthRaster.dll"
  if (Test-Path $depthDll) {
    $stageCsharp = Join-Path $stage "csharp"
    New-Item -ItemType Directory -Path $stageCsharp -Force | Out-Null
    Copy-Item $depthDll $stageCsharp
  }
  Copy-Item (Join-Path $projectRoot "assets") $stage -Recurse
  # Public server list settings (same file the Mac version reads).
  $supabaseConfig = Join-Path $projectRoot "supabase_config.lua"
  if (Test-Path $supabaseConfig) { Copy-Item $supabaseConfig $stage }

  $licenses = Join-Path $msys2Root "mingw64\share\licenses"
  if (Test-Path $licenses) {
    Copy-Item $licenses (Join-Path $stage "runtime\licenses") -Recurse
  }

  $toMsysPath = {
    param([string]$Path)
    $Path = $Path -replace '\\', '/'
    if ($Path -match '^([A-Za-z]):/(.*)$') {
      return "/$($Matches[1].ToLower())/$($Matches[2])"
    }
    return $Path
  }
  $quoteForBash = {
    param([string]$Text)
    return "'" + $Text.Replace("'", "'""'""'") + "'"
  }
  $msysSource = & $toMsysPath (Join-Path $projectRoot "run_game_launcher.cpp")
  $msysLauncher = & $toMsysPath $launcher
  $bashSource = & $quoteForBash $msysSource
  $bashLauncher = & $quoteForBash $msysLauncher
  $compileCommand = "export PATH=/mingw64/bin:`$PATH; g++ -std=c++17 -O2 -mwindows -municode -static -static-libgcc -static-libstdc++ $bashSource -o $bashLauncher"
  & (Join-Path $msys2Root "usr\bin\bash.exe") "--login" "-lc" $compileCommand
  if ($LASTEXITCODE -ne 0 -or -not (Test-Path $launcher)) {
    throw "Could not build Lua3DEngine.exe for the portable game."
  }

  Compress-Archive -Path (Join-Path $stage "*") -DestinationPath $zipPath `
    -CompressionLevel Optimal -Force
  Write-Host "Created portable game ZIP: $zipPath"
  Write-Host "Extract the ZIP, then double-click Lua3DEngine.exe inside the extracted folder."
  Write-Host "The EXE needs the adjacent runtime and game files; do not run it from inside the ZIP."
}
finally {
  if (Test-Path $stage) {
    Remove-Item $stage -Recurse -Force
  }
}
