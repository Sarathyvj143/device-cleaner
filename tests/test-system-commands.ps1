# Replaces the real Windows commands with stand-ins, so nothing on this computer changes.
$script = Join-Path $PSScriptRoot '..\scripts\system-commands.ps1'
$bad = 0; $global:calls = @()
function Check($name, $ok) { if ($ok) { "ok   $name" } else { "FAIL $name"; $script:bad++ } }
function global:dism.exe { $global:calls += "dism $args"; $global:LASTEXITCODE = $global:fake }
function global:powercfg.exe { $global:calls += "powercfg $args"; $global:LASTEXITCODE = $global:fake }
function global:compact.exe { $global:calls += "compact $args"; $global:LASTEXITCODE = $global:fake }
function global:Delete-DeliveryOptimizationCache { [CmdletBinding()]param([switch]$Force) $global:calls += 'delivery' }
function global:Clear-RecycleBin { [CmdletBinding()]param([string]$DriveLetter, [switch]$Force) $global:calls += "bin $DriveLetter" }
$names = 'old-updates', 'update-sharing-cache', 'compress-windows', 'recycle-bin'
if ([IO.File]::Exists("$env:SystemDrive\hiberfil.sys")) { $names += 'hibernation-off' }
$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
$global:fake = 0

$out = (& $script -Mode List) -join "`n"
Check 'list works' ($LASTEXITCODE -eq 0 -and $out -match 'supported  old-updates')
foreach ($n in 'diskpart', 'format', 'old-updates; whoami', '', '*') { $null = & $script -Mode Run -Name $n -Execute; Check "refuses '$n'" ($LASTEXITCODE -eq 2) }
foreach ($n in $names) { $null = & $script -Mode Run -Name $n; Check "previews $n" ($LASTEXITCODE -eq 0) }
Check 'list, refusals and previews run nothing' ($global:calls.Count -eq 0)
foreach ($n in $names) {
    $global:calls = @(); $out = (& $script -Mode Run -Name $n -Execute) -join ' '; $code = $LASTEXITCODE
    if ($n -ne 'recycle-bin' -and -not $admin) { Check "$n needs administrator" ($code -eq 2 -and $global:calls.Count -eq 0) }
    elseif ($out -match 'waiting for a restart') { Check "$n waits for a restart" ($code -eq 2 -and $global:calls.Count -eq 0) }
    else { Check "runs $n once" ($code -eq 0 -and $global:calls.Count -eq 1 -and $out -match 'DONE') }
}
if ($admin) {
    $global:fake = 5; $null = & $script -Mode Run -Name compress-windows -Execute; Check 'reports a failed command' ($LASTEXITCODE -eq 1)
}
Check 'never resets the update store' ((Get-Content $script -Raw) -notmatch 'ResetBase')
"$bad failed (administrator: $admin)"; exit [int]($bad -gt 0)
