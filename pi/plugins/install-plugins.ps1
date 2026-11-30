# Install the recommended pi plugins (idempotent).
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File pi/plugins/install-plugins.ps1
#   powershell -NoProfile -ExecutionPolicy Bypass -File pi/plugins/install-plugins.ps1 -DryRun
#
# ASCII-only on purpose: PowerShell 5.1 reads BOM-less .ps1 using the ANSI code page,
# so non-ASCII text in a BOM-less script can break the parser.
#Requires -Version 5.1
[CmdletBinding()]
param([switch]$DryRun)

$ErrorActionPreference = 'Stop'

# Order does not matter; keep it in step with plugins/README.md
$Packages = @(
    'pi-subagents'
    'pi-web-access'
    '@plannotator/pi-extension'
    'cc-safety-net'
)

function Write-Step ([string]$m) { Write-Host "==> $m" -ForegroundColor Cyan }
function Write-Ok   ([string]$m) { Write-Host "    OK  $m" -ForegroundColor Green }
function Write-Warn2([string]$m) { Write-Host "    !!  $m" -ForegroundColor Yellow }

Write-Step "Preflight"
$pi = Get-Command pi -ErrorAction SilentlyContinue
if (-not $pi) { throw "pi not found on PATH. Install pi first." }
Write-Ok "pi -> $($pi.Source)"

$listRaw = & pi list 2>&1 | Out-String
if ($LASTEXITCODE -ne 0) { throw "pi list failed: $listRaw" }
$installed = @()
foreach ($line in ($listRaw -split "`r?`n")) {
    if ($line -match 'npm:(\S+)') { $installed += $Matches[1] }
}
Write-Ok "Already installed: $($installed.Count) package(s)"

Write-Step "Plan"
$todo = @()
foreach ($p in $Packages) {
    if ($installed -contains $p) { Write-Ok "$p (skip)" } else { Write-Warn2 "$p (will install)"; $todo += $p }
}
if ($todo.Count -eq 0) { Write-Host ""; Write-Ok "Nothing to do (idempotent)."; exit 0 }
if ($DryRun) { Write-Host ""; Write-Host "DryRun: nothing installed." -ForegroundColor Yellow; exit 0 }

Write-Step "Install"
$failed = @()
foreach ($p in $todo) {
    $source = "npm:$p"
    Write-Host "    installing $source ..."
    $out = & pi install $source 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0) {
        Write-Warn2 "$p FAILED"
        Write-Host $out
        $failed += $p
    } else {
        Write-Ok "$p installed"
    }
}

Write-Step "Verify"
$after = & pi list 2>&1 | Out-String
$missing = @()
foreach ($p in $Packages) { if ($after -notmatch [regex]::Escape($p)) { $missing += $p } }
if ($missing.Count -eq 0) {
    Write-Ok "All $($Packages.Count) packages are listed by 'pi list'"
} else {
    Write-Warn2 "Not listed after install: $($missing -join ', ')"
}

Write-Host ""
Write-Host "Next steps:" -ForegroundColor Cyan
Write-Host "  1. Restart pi or run /reload (extensions load at session start)"
Write-Host "  2. Check the tool list grew: pi --mode json --print `"ok`" | Select-String subagent"
Write-Host "  3. Regression: bash pi/plugins/verify.sh"
if ($failed.Count -gt 0) {
    Write-Host ""
    Write-Warn2 "Failed packages: $($failed -join ', ')"
    exit 1
}
