# Installer: write the UTF-8 console-code-page prefix into pi's user settings.
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File setup.ps1
#   powershell -NoProfile -ExecutionPolicy Bypass -File setup.ps1 -DryRun
#
# Deliberately ASCII-only: PowerShell 5.1 reads BOM-less .ps1 files using the ANSI
# code page (936/1252), so non-ASCII text in a BOM-less script is decoded as mojibake
# and can break the parser. Keeping scripts ASCII avoids the problem entirely.
#
# Design notes:
#   * Idempotent: exits without touching the file when the value already matches.
#   * Surgical text edit (regex), NOT ConvertTo-Json: PS 5.1 would reformat the whole
#     file and escape ">" and "&" into \u003e / \u0026, damaging human readability.
#   * Backs up before writing, then re-reads and JSON-parses to verify.
#Requires -Version 5.1
[CmdletBinding()]
param(
    [switch]$DryRun,
    [string]$SettingsPath = (Join-Path $HOME '.pi\agent\settings.json')
)

$ErrorActionPreference = 'Stop'
$KeyName  = 'shellCommandPrefix'
$KeyValue = 'chcp.com 65001 >/dev/null 2>&1 || true'

function Write-Step ([string]$msg) { Write-Host "==> $msg" -ForegroundColor Cyan }
function Write-Ok   ([string]$msg) { Write-Host "    OK  $msg" -ForegroundColor Green }
function Write-Warn2([string]$msg) { Write-Host "    !!  $msg" -ForegroundColor Yellow }

# JSON-escape a string value (only backslash and double quote matter here)
function ConvertTo-JsonString([string]$s) {
    $s -replace '\\', '\\' -replace '"', '\"'
}

# ---------- 1. preflight ----------
Write-Step "Preflight"
if ($PSVersionTable.PSVersion.Major -lt 5) { throw "PowerShell 5.1 or newer is required." }

$chcp = Get-Command chcp.com -ErrorAction SilentlyContinue
if (-not $chcp) {
    Write-Warn2 "chcp.com not found (not native Windows / WSL?). The prefix degrades to a silent no-op."
} else {
    Write-Ok "chcp.com -> $($chcp.Source)"
}

# ---------- 2. read ----------
Write-Step "Read config: $SettingsPath"
if (Test-Path -LiteralPath $SettingsPath) {
    $raw = Get-Content -LiteralPath $SettingsPath -Raw -Encoding UTF8
    if ($null -eq $raw) { $raw = '' }
    if ($raw.Trim().Length -eq 0) { $raw = "{}" }
    try { $null = $raw | ConvertFrom-Json }
    catch { throw "Existing settings are not valid JSON; aborting to avoid corrupting the file. $($_.Exception.Message)" }
    Write-Ok "Loaded existing settings ($($raw.Length) chars)"
} else {
    $raw = "{}"
    Write-Warn2 "Settings file does not exist; it will be created."
}

$existing = $null
$hasKey = [regex]::IsMatch($raw, '"' + [regex]::Escape($KeyName) + '"\s*:')
if ($hasKey) {
    $m = [regex]::Match($raw, '"' + [regex]::Escape($KeyName) + '"\s*:\s*"((?:[^"\\]|\\.)*)"')
    if ($m.Success) { $existing = $m.Groups[1].Value }
}

# ---------- 3. decide ----------
Write-Step "Target value"
Write-Host "    $KeyName = $KeyValue"
$already = ($existing -eq $KeyValue)
if ($already) {
    Write-Ok "Already set to the target value; nothing to do (idempotent)."
} elseif ($null -ne $existing) {
    Write-Warn2 "Will overwrite existing value: $existing"
}

if ($DryRun) {
    Write-Host ""
    Write-Host "DryRun: no file was written." -ForegroundColor Yellow
    return
}
if ($already) { return }

# ---------- 4. compute new content (surgical edit) ----------
$escaped = ConvertTo-JsonString $KeyValue
$keyPattern = '"' + [regex]::Escape($KeyName) + '"\s*:\s*"(?:[^"\\]|\\.)*"'

if ($hasKey) {
    $new = [regex]::Replace($raw, $keyPattern, '"' + $KeyName + '": "' + $escaped + '"')
} else {
    $closeAt = $raw.LastIndexOf('}')
    if ($closeAt -lt 0) { throw "Settings file has no closing brace; aborting." }
    $head = $raw.Substring(0, $closeAt).TrimEnd()
    $tail = $raw.Substring($closeAt)
    if ($head -match '\{\s*$') {
        # empty object: {"  } -> insert without a leading comma
        $new = $head + "`n  `"$KeyName`": `"$escaped`"`n" + $tail
    } else {
        $new = $head + ",`n  `"$KeyName`": `"$escaped`"`n" + $tail
    }
}

# validate BEFORE writing
try {
    $parsed = $new | ConvertFrom-Json
} catch {
    throw "Refusing to write: the edited content is not valid JSON. $($_.Exception.Message)"
}
if ($parsed.$KeyName -ne $KeyValue) { throw "Refusing to write: edited content does not carry the expected value." }
Write-Ok "Edited content is valid JSON"

# ---------- 5. backup + write ----------
Write-Step "Backup and write"
$dir = Split-Path -Parent $SettingsPath
if ($dir -and -not (Test-Path -LiteralPath $dir)) {
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
}
if (Test-Path -LiteralPath $SettingsPath) {
    $stamp  = Get-Date -Format 'yyyyMMdd-HHmmss'
    $backup = "$SettingsPath.bak-$stamp"
    Copy-Item -LiteralPath $SettingsPath -Destination $backup -Force
    Write-Ok "Backup -> $backup"
}

# UTF-8 without BOM (Set-Content -Encoding UTF8 on PS 5.1 would add a BOM)
[IO.File]::WriteAllText($SettingsPath, $new, [Text.UTF8Encoding]::new($false))
Write-Ok "Written (UTF-8, no BOM)"

# ---------- 6. read back ----------
Write-Step "Verify by re-reading"
$check = Get-Content -LiteralPath $SettingsPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($check.$KeyName -ne $KeyValue) { throw "Verification failed: $KeyName does not hold the expected value." }
Write-Ok "Valid JSON, $KeyName is in place"

$bytes = [IO.File]::ReadAllBytes($SettingsPath)
if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) {
    Write-Warn2 "File starts with a UTF-8 BOM"
} else {
    Write-Ok "No BOM"
}

# ---------- 7. next steps ----------
Write-Host ""
Write-Host "Next steps:" -ForegroundColor Cyan
Write-Host "  1. Restart pi or run /reload (the key is read when the session is built)"
Write-Host "  2. Verify:"
Write-Host '       cmd //c chcp                                                       # -> Active code page: 65001' -ForegroundColor Gray
Write-Host '       powershell -NoProfile -Command "[Console]::OutputEncoding.WebName" # -> utf-8' -ForegroundColor Gray
Write-Host '       printf "\xe4\xb8\xad\xe6\x96\x87" | xxd -p                          # -> e4b8ade69687' -ForegroundColor Gray
Write-Host "  3. Full regression: cd pi/windows-utf8 && bash scripts/run-all.sh   # expect PASS=111 FAIL=0"
