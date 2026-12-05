param(
  [Parameter(Mandatory = $true)]
  [string]$Model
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
  Where-Object {
    Test-Path (Join-Path $_ "mingw64\bin\g++.exe")
  } |
  Select-Object -First 1

if (-not $msys2Root) {
  throw "No MSYS2 MinGW64 g++ compiler was found."
}

$mingwBin = Join-Path $msys2Root "mingw64\bin"
$gpp = Join-Path $mingwBin "g++.exe"
$bash = Join-Path $msys2Root "usr\bin\bash.exe"
$jsonInclude = Join-Path $msys2Root "mingw64\include\json-c"
$jsonLib = Join-Path $msys2Root "mingw64\lib"

if (-not (Test-Path $jsonInclude)) {
  $pacman = Join-Path $msys2Root "usr\bin\pacman.exe"
  if (-not (Test-Path $pacman)) {
    throw "json-c is not installed and MSYS2 pacman could not be found."
  }

  Write-Host "Installing mingw-w64-x86_64-json-c with MSYS2..."
  & $pacman "-S", "--needed", "--noconfirm", "mingw-w64-x86_64-json-c"
  if ($LASTEXITCODE -ne 0) {
    throw "Could not install mingw-w64-x86_64-json-c."
  }
}

$modelPath = $Model
if (-not [System.IO.Path]::IsPathRooted($modelPath)) {
  $modelPath = Join-Path $projectRoot $modelPath
}
if (-not (Test-Path $modelPath -PathType Leaf)) {
  throw "GLB model not found: $modelPath"
}

$output = Join-Path $projectRoot "glb_check.exe"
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

$msysProjectRoot = & $toMsysPath $projectRoot
$msysSource = & $toMsysPath (Join-Path $projectRoot "glb_check.cpp")
$msysOutput = & $toMsysPath $output
$bashProjectRoot = & $quoteForBash $msysProjectRoot
$bashSource = & $quoteForBash $msysSource
$bashOutput = & $quoteForBash $msysOutput
$compileCommand = "export PATH=/mingw64/bin:`$PATH; cd $bashProjectRoot; g++ -std=c++17 -O2 $bashSource -ljson-c -o $bashOutput"

& $bash "--login" "-lc" $compileCommand
if ($LASTEXITCODE -ne 0) {
  throw "Could not compile glb_check.cpp."
}

Write-Host ""
Write-Host "Checking $modelPath"
$env:PATH = $mingwBin + ";" + $env:PATH
& $output $modelPath
if ($LASTEXITCODE -ne 0) {
  throw "GLB check failed with status $LASTEXITCODE."
}
