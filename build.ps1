#!/usr/bin/env pwsh
# Zeron has no pre-build hook, so compile the Java facades before every Zeron command.
# With no arguments this runs `zeron build`; otherwise it forwards the arguments, such as
# `./build.ps1 test` or `./build.ps1 run`.
param(
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]] $ZeronArguments
)

$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

$classes = Join-Path $PSScriptRoot 'java/classes'
New-Item -ItemType Directory -Force -Path $classes | Out-Null

$sources = Get-ChildItem (Join-Path $PSScriptRoot 'java/juno/host') -Filter '*.java' |
    ForEach-Object { $_.FullName }
if (-not $sources) {
    Write-Error 'No Java facade sources found under java/juno/host.'
}

& javac -d $classes @sources
if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}

if (-not $ZeronArguments) {
    $ZeronArguments = @('build')
}

& zeron @ZeronArguments
exit $LASTEXITCODE
