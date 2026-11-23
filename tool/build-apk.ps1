param(
    [ValidateSet("debug", "profile", "release")]
    [string]$Mode = "release",
    [switch]$SplitPerAbi
)

$ErrorActionPreference = "Stop"
$repositoryRoot = Split-Path -Parent $PSScriptRoot
Set-Location $repositoryRoot

$versionLine = Get-Content "pubspec.yaml" |
    Where-Object { $_ -match "^\s*version\s*:" } |
    Select-Object -First 1
if (-not $versionLine) {
    throw "Could not find the app version in pubspec.yaml."
}

$versionMatch = [regex]::Match(
    $versionLine,
    '^\s*version\s*:\s*["'']?([^"''\s#]+)'
)
if (-not $versionMatch.Success) {
    throw "Could not parse the app version from pubspec.yaml."
}

$version = $versionMatch.Groups[1].Value -replace "\+", "-"
$version = $version -replace "[^A-Za-z0-9._-]", "-"

$buildArguments = @("build", "apk", "--$Mode")
if ($SplitPerAbi) {
    $buildArguments += "--split-per-abi"
}

& flutter @buildArguments
if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}

$apkDirectory = Join-Path $repositoryRoot "build\app\outputs\flutter-apk"
if ($SplitPerAbi) {
    $apkFiles = @(
        Get-ChildItem -LiteralPath $apkDirectory -Filter "app-*$Mode.apk" -File
    )
} else {
    $apkPath = Join-Path $apkDirectory "app-$Mode.apk"
    $apkFiles = if (Test-Path -LiteralPath $apkPath -PathType Leaf) {
        @(Get-Item -LiteralPath $apkPath)
    } else {
        @()
    }
}
if ($apkFiles.Count -eq 0) {
    throw "Flutter completed without producing an APK in $apkDirectory."
}

foreach ($apk in $apkFiles) {
    $variant = $apk.BaseName.Substring("app-".Length)
    $newName = "LUMINHAW-v$version-$variant.apk"
    $destination = Join-Path $apkDirectory $newName
    Move-Item -LiteralPath $apk.FullName -Destination $destination -Force
    Write-Output "Created $destination"
}
