#!/usr/bin/env pwsh
$ErrorActionPreference = "Stop"

function Resolve-MoonBin {
    if ($env:MOON_BIN -and (Test-Path $env:MOON_BIN)) {
        return $env:MOON_BIN
    }
    $known = "D:\Moonbit\bin\moon.exe"
    if (Test-Path $known) {
        return $known
    }
    $cmd = Get-Command moon.exe -ErrorAction SilentlyContinue
    if ($cmd) {
        return $cmd.Source
    }
    $cmd2 = Get-Command moon -ErrorAction SilentlyContinue
    if ($cmd2) {
        return $cmd2.Source
    }
    throw "Could not locate moon.exe or moon binary."
}

$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root
if (Test-Path "D:\Moonbit") {
    $env:MOON_HOME = "D:\Moonbit"
}
$Moon = Resolve-MoonBin
$Passed = 0
$Failed = 0

function Invoke-Step {
    param(
        [string]$Label,
        [string]$Exe,
        [string[]]$CmdArgs
    )
    Write-Host ">>> $Label"
    & $Exe @CmdArgs
    if ($LASTEXITCODE -eq 0) {
        Write-Host "[PASS] $Label" -ForegroundColor Green
        $script:Passed++
    } else {
        Write-Host "[FAIL] $Label (exit $LASTEXITCODE)" -ForegroundColor Red
        $script:Failed++
    }
}

Invoke-Step "moon fmt --check" $Moon @("fmt", "--check")
Invoke-Step "moon check --target native --deny-warn" $Moon @("check", "--target", "native", "--deny-warn")
Invoke-Step "moon check --target js --deny-warn" $Moon @("check", "--target", "js", "--deny-warn")
Invoke-Step "moon check --target wasm-gc --deny-warn" $Moon @("check", "--target", "wasm-gc", "--deny-warn")
Invoke-Step "moon test --target native --deny-warn" $Moon @("test", "--target", "native", "--deny-warn")
Invoke-Step "moon test --target js --deny-warn" $Moon @("test", "--target", "js", "--deny-warn")
Invoke-Step "moon test --target wasm-gc --deny-warn" $Moon @("test", "--target", "wasm-gc", "--deny-warn")
Invoke-Step "moon build" $Moon @("build")
Invoke-Step "moon info" $Moon @("info")

foreach ($target in @("native", "js", "wasm-gc")) {
    Invoke-Step "CLI version ($target)" $Moon @("run", "--target", $target, "cmd/main", "--", "version")
    Invoke-Step "CLI help ($target)" $Moon @("run", "--target", $target, "cmd/main", "--", "help")
}

$Examples = @(
    "basic_uper",
    "v2x_cam",
    "rrc_choice",
    "aper_aligned",
    "bit_trace",
    "extensible_open_type",
    "permitted_alphabet",
    "fragmentation_16k",
    "asn_parser_cli",
    "adversarial_budget"
)
foreach ($ex in $Examples) {
    Invoke-Step "example: $ex" $Moon @("run", "examples/$ex")
}

Invoke-Step "External differential oracle (asn1tools)" "python" @("scripts/diff_asn1tools.py")
Invoke-Step "LOC count" "python" @("scripts/count_code.py")
Invoke-Step "moon package --list" $Moon @("package", "--list")

Write-Host ""
Write-Host "Verification Matrix Summary: $Passed passed, $Failed failed."
if ($Failed -gt 0) {
    exit 1
}
exit 0
