<#
Finds which built-in Windows cleanup commands this computer supports, and runs one by name.
Only the commands below can run. Nothing changes unless -Execute is given.

  -Mode List                     show the supported commands, what each one frees and costs
  -Mode Run -Name <name>         preview one command; add -Execute to run it

Exit codes: 0 done, 1 the command failed, 2 refused
#>
param(
    [ValidateSet('List', 'Run')][string]$Mode = 'List',
    [string]$Name,
    [switch]$Execute
)
$ProgressPreference = 'SilentlyContinue'
function Deny([string]$Reason) { Write-Output "REFUSED: $Reason"; exit 2 }
function Has([string]$Command) { [bool](Get-Command $Command -ErrorAction SilentlyContinue) }
function GB($Bytes) { '{0:N2} GB' -f ([double]$Bytes / 1GB) }
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
$version = [Environment]::OSVersion.Version
# Windows locks this file, so Get-Item and Test-Path do not see it. Listing the folder does.
$hiber = Get-ChildItem -LiteralPath "$env:SystemDrive\" -Filter hiberfil.sys -Force -ErrorAction SilentlyContinue

$commands = @(
    @{  Name = 'old-updates'; Admin = $true; Supported = ($version.Major -ge 10 -and (Has 'dism.exe'))
        Shows = 'dism.exe /Online /Cleanup-Image /StartComponentCleanup'
        Gain = { 'unknown until Windows checks' }
        Cost = 'Older versions of installed updates are removed at once, so you cannot go back to them. Can take many minutes.'
        Run = { dism.exe /Online /Cleanup-Image /StartComponentCleanup /English | Where-Object { $_ -and $_ -notmatch '%' } } }
    @{  Name = 'update-sharing-cache'; Admin = $true; Supported = (Has 'Delete-DeliveryOptimizationCache')
        Shows = 'Delete-DeliveryOptimizationCache -Force'
        Gain = { 'see Delivery Optimization in the scan' }
        Cost = 'None for most people. Windows downloads update files again if it needs them.'
        Run = { Delete-DeliveryOptimizationCache -Force -ErrorAction Stop; $global:LASTEXITCODE = 0 } }
    @{  Name = 'hibernation-off'; Admin = $true; Supported = ([bool]$hiber -and (Has 'powercfg.exe'))
        Shows = 'powercfg.exe /hibernate off'
        Gain = { GB $hiber.Length }
        Cost = 'Turns off Hibernate and Fast Startup. On a laptop, unsaved work is lost if the battery runs out during sleep. Undo: powercfg /hibernate on'
        Run = { powercfg.exe /hibernate off } }
    @{  Name = 'compress-windows'; Admin = $true; Supported = ($version.Major -ge 10 -and (Has 'compact.exe'))
        Shows = 'compact.exe /CompactOS:always'
        Gain = { 'often 1 to 2 GB, nothing if Windows is already compressed' }
        Cost = 'Deletes nothing. Windows may be slightly slower. Takes several minutes. Undo: compact /CompactOS:never'
        Run = { compact.exe /CompactOS:always | Select-Object -Last 3 } }
    @{  Name = 'recycle-bin'; Admin = $false; Supported = (Has 'Clear-RecycleBin')
        Shows = "Clear-RecycleBin -DriveLetter $($env:SystemDrive[0]) -Force"
        Gain = { 'see Recycle Bin in the scan' }
        Cost = 'Deleted files cannot be restored afterwards. Ask the user to look inside first.'
        Run = { Clear-RecycleBin -DriveLetter $env:SystemDrive[0] -Force -ErrorAction Stop; $global:LASTEXITCODE = 0 } }
)

if ($Mode -eq 'List') {
    "System: Windows $version, administrator: $isAdmin"
    foreach ($c in $commands) {
        if (-not $c.Supported) { "not available  $($c.Name)"; continue }
        "supported  $($c.Name)  |  $($c.Shows)"
        "  frees: $(& $c.Gain)  |  administrator needed: $($c.Admin)"
        "  cost: $($c.Cost)"
    }
    if (Has 'cleanmgr.exe') { 'the user runs it  Disk Cleanup  |  cleanmgr.exe'; '  Opens a window to choose from. Leave Downloads unticked, because it empties that folder.' }
    if ($version.Major -ge 10) { 'the user runs it  Storage Sense  |  Settings > System > Storage' }
    exit 0
}

$pick = $commands | Where-Object { $_.Name -eq $Name }
if (-not $pick) { Deny "unknown command name. Use one of: $(($commands | ForEach-Object { $_.Name }) -join ', ')" }
if (-not $pick.Supported) { Deny "this computer does not support $Name, or it is already off" }
if (-not $Execute) { "PREVIEW: would run  $($pick.Shows)"; "cost: $($pick.Cost)"; exit 0 }
if ($pick.Admin -and -not $isAdmin) { Deny "needs administrator rights. The user can run this in Terminal (Admin): $($pick.Shows)" }
if ($Name -eq 'old-updates' -and (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending')) { Deny 'Windows is waiting for a restart to finish an update. Restart first' }

$drive = New-Object IO.DriveInfo $env:SystemDrive
$before = $drive.AvailableFreeSpace
$code = 0
try { & $pick.Run; $code = $LASTEXITCODE } catch { Write-Output $_.Exception.Message; $code = 1 }
# DISM returns 3010 when it worked and a restart is needed.
if ($code -ne 0 -and $code -ne 3010) { "FAILED: $($pick.Shows) returned $code"; exit 1 }
'DONE: {0} | free space {1} before, {2} after{3}' -f $pick.Shows, (GB $before), (GB $drive.AvailableFreeSpace), $(if ($code -eq 3010) { ' | restart needed' })
exit 0
