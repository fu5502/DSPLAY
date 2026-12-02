param(
  [ValidateSet('windows', 'android-arm64', 'android-armv7', 'android-x86_64', 'android', 'all')]
  [string]$Target = 'windows'
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path $PSScriptRoot -Parent
$crateDir = Join-Path $repoRoot 'native\ttplay_stream'

function Resolve-AndroidNdkDir {
  $candidates = New-Object System.Collections.Generic.List[string]
  if ($env:ANDROID_NDK_HOME) { $candidates.Add($env:ANDROID_NDK_HOME) }
  if ($env:ANDROID_NDK_ROOT) { $candidates.Add($env:ANDROID_NDK_ROOT) }
  if ($env:ANDROID_SDK_ROOT) { $candidates.Add((Join-Path $env:ANDROID_SDK_ROOT 'ndk\29.0.14206865')) }
  if ($env:ANDROID_HOME) { $candidates.Add((Join-Path $env:ANDROID_HOME 'ndk\29.0.14206865')) }

  $localProps = Join-Path $repoRoot 'android\local.properties'
  if (Test-Path $localProps) {
    $sdkLine = Get-Content $localProps | Where-Object { $_ -match '^\s*sdk\.dir=' } | Select-Object -First 1
    if ($sdkLine) {
      $rawSdk = ($sdkLine -replace '^\s*sdk\.dir=', '').Trim()
      $sdkDir = $rawSdk -replace '\\\\', '\' -replace '\\:', ':'
      $ndkBase = Join-Path $sdkDir 'ndk'
      $candidates.Add((Join-Path $ndkBase '29.0.14206865'))
      if (Test-Path $ndkBase) {
        Get-ChildItem $ndkBase -Directory | Sort-Object Name -Descending | ForEach-Object {
          $candidates.Add($_.FullName)
        }
      }
    }
  }

  foreach ($dir in $candidates) {
    if ($dir -and (Test-Path (Join-Path $dir 'toolchains\llvm\prebuilt\windows-x86_64\bin'))) {
      return $dir
    }
  }
  throw 'Unable to locate Android NDK (checked ANDROID_NDK_HOME, ANDROID_NDK_ROOT, ANDROID_SDK_ROOT, ANDROID_HOME, android/local.properties).'
}

function Build-AndroidTarget {
  param(
    [string]$RustTarget,
    [string]$Abi,
    [string]$ClangPrefix,
    [string]$ToolchainDir
  )

  $installed = rustup target list --installed
  if ($installed -notcontains $RustTarget) {
    throw "Rust target '$RustTarget' is not installed. Run: rustup target add $RustTarget"
  }

  $tripleUnder = $RustTarget -replace '-', '_'
  $tripleUpper = $tripleUnder.ToUpperInvariant()
  $clang = Join-Path $ToolchainDir "$ClangPrefix-clang.cmd"
  $ar = Join-Path $ToolchainDir 'llvm-ar.exe'
  $ranlib = Join-Path $ToolchainDir 'llvm-ranlib.exe'

  if (-not (Test-Path $clang)) { throw "Missing NDK compiler: $clang" }
  if (-not (Test-Path $ar)) { throw "Missing NDK archiver: $ar" }
  if (-not (Test-Path $ranlib)) { throw "Missing NDK ranlib: $ranlib" }

  Write-Host "Building libttplay_stream.so for Android $Abi ($RustTarget)..."
  Set-Item "Env:RANLIB" $ranlib
  Set-Item "Env:AR_$tripleUnder" $ar
  Set-Item "Env:CC_$tripleUnder" $clang
  Set-Item "Env:CARGO_TARGET_${tripleUpper}_LINKER" $clang
  Set-Item "Env:CARGO_TARGET_${tripleUpper}_RUSTFLAGS" '-C link-arg=-Wl,-z,max-page-size=16384'

  cargo build --release --target $RustTarget
  if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

  $builtSo = Join-Path $crateDir "target\$RustTarget\release\libttplay_stream.so"
  if (-not (Test-Path $builtSo)) { throw "Expected built library not found: $builtSo" }

  $jniOutDir = Join-Path $repoRoot "android\app\src\main\jniLibs\$Abi"
  New-Item -ItemType Directory -Force -Path $jniOutDir | Out-Null
  Copy-Item -Force $builtSo (Join-Path $jniOutDir 'libttplay_stream.so')
}

Push-Location $crateDir
try {
  if ($Target -eq 'windows' -or $Target -eq 'all') {
    Write-Host 'Building ttplay_stream.dll for Windows...'
    cargo build --release
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
  }

  $androidMap = @{
    'android-arm64'  = @('aarch64-linux-android', 'arm64-v8a', 'aarch64-linux-android25')
    'android-armv7'  = @('armv7-linux-androideabi', 'armeabi-v7a', 'armv7a-linux-androideabi25')
    'android-x86_64' = @('x86_64-linux-android', 'x86_64', 'x86_64-linux-android25')
  }

  $selectedAndroid = if ($Target -eq 'android' -or $Target -eq 'all') {
    @('android-arm64', 'android-armv7', 'android-x86_64')
  } elseif ($androidMap.ContainsKey($Target)) {
    @($Target)
  } else {
    @()
  }

  if ($selectedAndroid.Count -gt 0) {
    $ndkDir = Resolve-AndroidNdkDir
    $toolchainDir = Join-Path $ndkDir 'toolchains\llvm\prebuilt\windows-x86_64\bin'
    Write-Host "Using Android NDK: $ndkDir"
    foreach ($item in $selectedAndroid) {
      $cfg = $androidMap[$item]
      Build-AndroidTarget -RustTarget $cfg[0] -Abi $cfg[1] -ClangPrefix $cfg[2] -ToolchainDir $toolchainDir
    }
  }
} finally {
  Pop-Location
}
