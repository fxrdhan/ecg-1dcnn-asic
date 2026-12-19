<#
.SYNOPSIS
    Interactive verification and evidence-display helper for ecg_input_buf (Verilog-2001).
.DESCRIPTION
    Runs on the user's own host, prints the real OS user/host (USERNAME@COMPUTERNAME),
    current path, and timestamp alongside optional name/NIM input, so the student can
    verify each stage and capture genuine screenshots on their own machine.
.EXAMPLE
    .\scripts\verify.ps1
    .\scripts\verify.ps1 -Step sim
    .\scripts\verify.ps1 -Step all -NoPause -NonInteractive
#>
[CmdletBinding()]
param(
    [ValidateSet("all", "sim", "docker", "quartus", "librelane")]
    [string]$Step = "all",
    [string]$Nama = "",
    [string]$Nim = "",
    [switch]$NonInteractive,
    [switch]$NoPause
)

$ErrorActionPreference = "Continue"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$ModRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$OsIdentity = "$env:USERNAME@$env:COMPUTERNAME"

if (-not $NonInteractive -and [string]::IsNullOrWhiteSpace($Nama)) {
    $Nama = Read-Host "Nama lengkap (kosongkan untuk hanya tampilkan user OS)"
    if (-not [string]::IsNullOrWhiteSpace($Nama) -and [string]::IsNullOrWhiteSpace($Nim)) {
        $Nim = Read-Host "NIM (opsional)"
    }
}

$DisplayLabel = if ([string]::IsNullOrWhiteSpace($Nama)) {
    $OsIdentity
} elseif ([string]::IsNullOrWhiteSpace($Nim)) {
    $Nama.Trim()
} else {
    "$($Nama.Trim()) ($($Nim.Trim()))"
}

function Show-Banner {
    param([string]$Title, [string]$Subtitle)
    try { $Host.UI.RawUI.WindowTitle = "$DisplayLabel - $Title (ecg_input_buf)" } catch {}
    if (-not $NoPause) { Clear-Host }
    $line = "=" * 98
    Write-Host $line -ForegroundColor Cyan
    if (-not [string]::IsNullOrWhiteSpace($Nama)) {
        Write-Host ("  Nama  : {0}" -f $DisplayLabel) -ForegroundColor Yellow
    }
    Write-Host ("  Host  : {0}  |  OS: Windows PowerShell {1}" -f $OsIdentity, $PSVersionTable.PSVersion.ToString()) -ForegroundColor Yellow
    Write-Host ("  Modul : ecg_input_buf (Verilog-2001)  |  {0}" -f $Subtitle) -ForegroundColor Yellow
    Write-Host ("  Path  : {0}" -f $ModRoot) -ForegroundColor Yellow
    Write-Host ("  Waktu : {0}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss K")) -ForegroundColor Yellow
    Write-Host $line -ForegroundColor Cyan
    Write-Host ""
}

function Wait-IfInteractive {
    param([string]$NextLabel)
    if ($Step -eq "all" -and -not $NoPause -and -not $NonInteractive) {
        Write-Host ""
        Read-Host "Ambil screenshot jika perlu, lalu tekan Enter untuk lanjut ke $NextLabel" | Out-Null
    }
}

function Run-Sim {
    Show-Banner -Title "Simulasi Verilog-2001" -Subtitle "32x8-bit INT8, Icarus Verilog"
    $iv = Get-Command iverilog -ErrorAction SilentlyContinue
    $vvp = Get-Command vvp -ErrorAction SilentlyContinue
    if (-not $iv -or -not $vvp) {
        Write-Host "[INFO] iverilog/vvp tidak ditemukan di PATH." -ForegroundColor Red
        Write-Host "       Pasang Icarus Verilog atau jalankan: .\scripts\verify.ps1 -Step docker" -ForegroundColor Gray
        return
    }
    Push-Location (Join-Path $ModRoot "tb")
    try {
        Write-Host "PS $((Get-Location).Path)> iverilog -V | Select-Object -First 1" -ForegroundColor Green
        iverilog -V | Select-Object -First 1
        Write-Host ""
        Write-Host "PS $((Get-Location).Path)> iverilog -g2001 -Wall -o tb_ecg_input_buf.vvp ..\src\ecg_input_buf.v tb_ecg_input_buf.v" -ForegroundColor Green
        iverilog -g2001 -Wall -o tb_ecg_input_buf.vvp ..\src\ecg_input_buf.v tb_ecg_input_buf.v
        Write-Host "Exit code: $LASTEXITCODE" -ForegroundColor Gray
        if ($LASTEXITCODE -eq 0) {
            Write-Host ""
            Write-Host "PS $((Get-Location).Path)> vvp tb_ecg_input_buf.vvp" -ForegroundColor Green
            vvp tb_ecg_input_buf.vvp
            Write-Host "Exit code: $LASTEXITCODE" -ForegroundColor Gray
        }
        Write-Host ""
        Write-Host "PS $((Get-Location).Path)> Get-ChildItem ..\src\*.v, .\*.v, .\*.vcd | Select-Object Name, Length" -ForegroundColor Green
        Get-ChildItem ..\src\*.v, .\*.v, .\*.vcd | Select-Object Name, Length | Format-Table -AutoSize
    } finally {
        Pop-Location
    }
}

function Run-Docker {
    Show-Banner -Title "Docker Lint & Sim" -Subtitle "ghcr.io/librelane/librelane:3.0.17"
    $dk = Get-Command docker -ErrorAction SilentlyContinue
    if (-not $dk) {
        Write-Host "[INFO] docker tidak ditemukan di PATH. Lewati langkah Docker atau nyalakan Docker Desktop." -ForegroundColor Red
        return
    }
    Push-Location $ModRoot
    try {
        Write-Host "PS $((Get-Location).Path)> docker compose run --rm lint" -ForegroundColor Green
        cmd /c "docker compose run --rm lint 2>&1"
        Write-Host "Exit code: $LASTEXITCODE" -ForegroundColor Gray
        Write-Host ""
        Write-Host "PS $((Get-Location).Path)> docker compose run --rm sim" -ForegroundColor Green
        cmd /c "docker compose run --rm sim 2>&1"
        Write-Host "Exit code: $LASTEXITCODE" -ForegroundColor Gray
    } finally {
        Pop-Location
    }
}

function Run-Quartus {
    Show-Banner -Title "Quartus 25.1 STA Report" -Subtitle "Cyclone V 5CSEMA5F31C6, 50 MHz (20.0 ns)"
    $rptDir = Join-Path $ModRoot "fpga\reports"
    if (-not (Test-Path $rptDir)) {
        Write-Host "[ERROR] Folder $rptDir tidak ditemukan." -ForegroundColor Red
        return
    }
    Push-Location $rptDir
    try {
        Write-Host "[1] Fmax Summary (ecg_input_buf.sta.rpt):" -ForegroundColor Green
        $rpt = Get-Content .\ecg_input_buf.sta.rpt
        for ($i = 0; $i -lt $rpt.Count; $i++) {
            if ($rpt[$i] -match "^; Slow 1100mV (85C|0C) Model Fmax Summary") {
                $rpt[$i..($i + 5)] | ForEach-Object { Write-Host "  $_" }
                Write-Host ""
            }
        }
        Write-Host "[2] Setup / Hold / MPW Summary - 4 PVT Corners (ecg_input_buf.sta.summary):" -ForegroundColor Green
        Get-Content .\ecg_input_buf.sta.summary |
            Where-Object { $_ -ne "" -and $_ -notmatch "^----" -and $_ -notmatch "^Timing Analyzer" } |
            ForEach-Object {
                if ($_ -match "^Type") {
                    $t = ($_ -replace "^Type\s*:\s*", "").Trim()
                    Write-Host ("  {0,-48}" -f $t) -NoNewline
                } elseif ($_ -match "^Slack") {
                    $s = ($_ -replace "^Slack\s*:\s*", "").Trim()
                    Write-Host ("Slack = {0,7} ns   " -f $s) -NoNewline -ForegroundColor White
                } elseif ($_ -match "^TNS") {
                    $n = ($_ -replace "^TNS\s*:\s*", "").Trim()
                    $tag = if ([double]$n -eq 0.0) { "[MET]" } else { "[CHECK]" }
                    Write-Host ("TNS = {0} ns  {1}" -f $n, $tag) -ForegroundColor Cyan
                }
            }
        Write-Host ""
        Write-Host "[Tip] Untuk kompilasi ulang di Quartus: cd fpga ; quartus_sh --flow compile ecg_input_buf" -ForegroundColor DarkGray
    } finally {
        Pop-Location
    }
}

function Run-LibreLane {
    Show-Banner -Title "LibreLane Sky130a Signoff" -Subtitle "LibreLane v3.0.17, sky130A, 20.0 ns / 50 MHz"
    $sigDir = Join-Path $ModRoot "librelane\signoff_sky130a"
    if (-not (Test-Path $sigDir)) {
        Write-Host "[ERROR] Folder $sigDir tidak ditemukan." -ForegroundColor Red
        return
    }
    Push-Location $sigDir
    try {
        $m = Get-Content -Raw .\metrics.json | ConvertFrom-Json
        $gds = Get-Item .\ecg_input_buf.gds -ErrorAction SilentlyContinue
        $gdsSize = if ($gds) { $gds.Length } else { 0 }
        Write-Host "[1] Manufacturability (manufacturability.rpt):" -ForegroundColor Green
        Get-Content -Encoding UTF8 .\manufacturability.rpt | Where-Object { $_.Trim() -ne "" } | ForEach-Object { Write-Host "  $_" }
        Write-Host ""
        Write-Host ("[2] Layout & Area  : Die {0} ({1} um^2) | Core {2} um^2 | Util {3:N2}%" -f `
            $m.'design__die__bbox', $m.'design__die__area', $m.'design__core__area', ($m.'design__instance__utilization' * 100)) -ForegroundColor White
        Write-Host ("    Instances      : {0} stdcells ({1} FF) | GDS: ecg_input_buf.gds ({2:N0} bytes)" -f `
            $m.'design__instance__count__stdcell', $m.'design__instance__count__class:sequential_cell', $gdsSize) -ForegroundColor White
        Write-Host ("[3] Signoff Counts : DRT DRC={0} | Magic DRC={1} | KLayout DRC={2} | LVS={3} | Antenna={4}/{5} | Power={6:N4} mW (worst)" -f `
            $m.'route__drc_errors', $m.'magic__drc_error__count', $m.'klayout__drc_error__count', `
            $m.'design__lvs_error__count', $m.'antenna__violating__nets', $m.'antenna__violating__pins', ($m.'power__total' * 1000)) -ForegroundColor White
        Write-Host ""
        Write-Host "[4] Post-PnR STA Multi-Corner Summary (sta_postpnr_summary.rpt):" -ForegroundColor Green
        Write-Host ("  {0,-20} {1,9} {2,8} {3,10} {4,10} {5,8} {6,8} {7,9}" -f `
            "Corner", "Hold WS", "HoldVio", "Setup WS", "Reg2Reg", "SetVio", "MaxCap", "MaxSlew") -ForegroundColor Cyan
        Write-Host ("  " + ("-" * 91)) -ForegroundColor DarkGray
        $sep = [char]0x2502
        Get-Content -Encoding UTF8 .\sta_postpnr_summary.rpt |
            Where-Object { $_ -like "$sep*" -and $_ -notmatch "Corner/Group" } |
            ForEach-Object {
                $c = $_.Split($sep) | ForEach-Object { $_.Trim() }
                if ($c.Count -ge 14 -and $c[1] -ne "") {
                    Write-Host ("  {0,-20} {1,9} {2,8} {3,10} {4,10} {5,8} {6,8} {7,9}" -f `
                        $c[1], $c[2], $c[5], $c[7], $c[8], $c[10], $c[12], $c[13])
                }
            }
        Write-Host ""
    } finally {
        Pop-Location
    }
}

switch ($Step) {
    "sim"       { Run-Sim }
    "docker"    { Run-Docker }
    "quartus"   { Run-Quartus }
    "librelane" { Run-LibreLane }
    "all" {
        Run-Sim
        Wait-IfInteractive "Quartus STA"
        Run-Quartus
        Wait-IfInteractive "LibreLane Signoff"
        Run-LibreLane
        if (Get-Command docker -ErrorAction SilentlyContinue) {
            Wait-IfInteractive "Docker Lint & Sim"
            Run-Docker
        }
    }
}
