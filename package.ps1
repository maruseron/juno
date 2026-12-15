#!/usr/bin/env pwsh
# Builds a ready-to-run Juno package under build/juno and a zip archive next to it.
# The package holds the program (lib/juno.jar), the Zeron runtime jars, the compiled
# Zeron standard library, and two launchers: bin/juno (POSIX) and bin/juno.cmd (Windows).
# Zeron is found from ZERON_HOME or from the zeron command on PATH.
param(
    [string] $ZeronHome = ''
)

$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

$versionText = Get-Content (Join-Path $PSScriptRoot 'src/cli/version.zn') -Raw
if ($versionText -notmatch 'programVersion\(\): String = "([^"]+)"') {
    Write-Error 'Cannot read the version from src/cli/version.zn.'
}
$version = $Matches[1]

if (-not $ZeronHome) { $ZeronHome = $env:ZERON_HOME }
if (-not $ZeronHome) {
    $zeron = Get-Command zeron -ErrorAction SilentlyContinue
    if (-not $zeron) {
        Write-Error 'zeron is not on PATH; install Zeron 0.11.0 or set ZERON_HOME.'
    }
    $ZeronHome = Split-Path (Split-Path $zeron.Source -Parent) -Parent
}

$zeronLib = Join-Path $ZeronHome 'lib'
$zeronJar = Join-Path $zeronLib 'zeron.jar'
$stdlib = Join-Path $zeronLib 'stdlib'
$indexJar = Get-ChildItem $zeronLib -Filter 'zeron-stdlib-index-*.jar' |
    Select-Object -First 1
if (-not (Test-Path $zeronJar) -or -not (Test-Path $stdlib) -or -not $indexJar) {
    Write-Error "The Zeron runtime is incomplete under $zeronLib; check ZERON_HOME ($ZeronHome)."
}

& (Join-Path $PSScriptRoot 'build.ps1')
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

$build = Join-Path $PSScriptRoot 'build'
$stage = Join-Path $build 'juno'
if (Test-Path $stage) { Remove-Item -Recurse -Force $stage }
$bin = Join-Path $stage 'bin'
$lib = Join-Path $stage 'lib'
New-Item -ItemType Directory -Force -Path $bin, $lib | Out-Null

$manifest = Join-Path $build 'manifest.txt'
$lines = @(
    'Main-Class: juno',
    "Class-Path: zeron.jar $($indexJar.Name) stdlib/",
    "Implementation-Version: $version"
)
[System.IO.File]::WriteAllText($manifest, ($lines -join "`n") + "`n")

$jar = Join-Path $lib 'juno.jar'
& jar --create --file $jar --manifest $manifest `
    -C (Join-Path $PSScriptRoot 'dist') . `
    -C (Join-Path $PSScriptRoot 'java/classes') .
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
Remove-Item -Force $manifest

Copy-Item -Path $zeronJar, $indexJar.FullName -Destination $lib
Copy-Item -Path $stdlib -Destination (Join-Path $lib 'stdlib') -Recurse
Copy-Item -Path (Join-Path $PSScriptRoot 'README.md') -Destination $stage
Copy-Item -Path (Join-Path $PSScriptRoot 'docs') -Destination (Join-Path $stage 'docs') -Recurse

$shLauncher = @'
#!/usr/bin/env sh
# Runs the packaged Juno program. Needs Java 25 or later on PATH.
set -eu
here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
exec java -jar "$here/../lib/juno.jar" "$@"
'@
$shText = $shLauncher.Replace("`r`n", "`n") + "`n"
[System.IO.File]::WriteAllText((Join-Path $bin 'juno'), $shText)

$cmdLauncher = @'
@echo off
rem Runs the packaged Juno program. Needs Java 25 or later on PATH.
java -jar "%~dp0..\lib\juno.jar" %*
exit /b %ERRORLEVEL%
'@
$cmdText = $cmdLauncher.Replace("`r`n", "`n").Replace("`n", "`r`n") + "`r`n"
[System.IO.File]::WriteAllText((Join-Path $bin 'juno.cmd'), $cmdText)

$archive = Join-Path $build "juno-$version.zip"
if (Test-Path $archive) { Remove-Item -Force $archive }
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [System.IO.Compression.ZipFile]::Open($archive, 'Create')
try {
    foreach ($file in Get-ChildItem $stage -Recurse -File) {
        $rel = $file.FullName.Substring($stage.Length + 1).Replace('\', '/')
        [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
            $zip, $file.FullName, "juno/$rel",
            [System.IO.Compression.CompressionLevel]::Optimal
        ) | Out-Null
    }
} finally {
    $zip.Dispose()
}

Write-Host "package: $stage"
Write-Host "archive: $archive"
