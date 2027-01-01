<#
Clears known cache folders, or moves one Downloads item to a holding folder.
Every other path is refused. Nothing changes unless -Execute is given.

  -Mode Cache  delete files inside an allowed cache folder (the folder itself stays)
  -Mode Hold   move one item from Downloads to ~/device-cleaner-trash (reversible)

Exit codes: 0 done, 1 finished but some items could not be removed, 2 refused
#>
param(
    [Parameter(Mandatory = $true)][ValidateSet('Cache', 'Hold')][string]$Mode,
    [Parameter(Mandatory = $true)][string]$Path,
    [ValidateRange(0, 87600)][int]$OlderThanHours = 24,
    [switch]$Execute
)
$ErrorActionPreference = 'Stop'

function Deny([string]$Reason) { Write-Output "REFUSED: $Reason"; exit 2 }

$userHome = [Environment]::GetFolderPath('UserProfile').TrimEnd('\')
$local = [Environment]::GetFolderPath('LocalApplicationData').TrimEnd('\')
if (-not $userHome -or -not $local) { Deny 'could not identify the user folders' }
$hold = "$userHome\device-cleaner-trash"

if ($Path -match '[*?<>|"]') { Deny 'wildcards and special characters are not allowed' }
if ($Path -notmatch '^[A-Za-z]:[\\/]') { Deny 'use a full local path such as C:\folder' }
if ($Path.Substring(2).Contains(':')) { Deny 'invalid path' }
$full = [IO.Path]::GetFullPath($Path).TrimEnd('\')
if (-not (Test-Path -LiteralPath $full)) { Deny "not found: $full" }

# A link anywhere in the path could lead outside the allowed folders.
$item = Get-Item -LiteralPath $full -Force
while ($item) {
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { Deny "path goes through a link: $($item.FullName)" }
    $item = if ($item -is [IO.FileInfo]) { $item.Directory } else { $item.Parent }
}

if ($Mode -eq 'Hold') {
    $downloads = "$userHome\Downloads\"
    if (-not $full.StartsWith($downloads, [StringComparison]::OrdinalIgnoreCase)) { Deny 'only items inside your Downloads folder can be moved' }
    if (-not $Execute) { Write-Output "PREVIEW: would move $full to $hold"; exit 0 }
    $target = Join-Path $hold (Get-Date -Format 'yyyyMMdd-HHmmss-fff')
    New-Item -ItemType Directory -Path $target -Force | Out-Null
    Move-Item -LiteralPath $full -Destination $target
    Write-Output "MOVED: $full to $target (space is freed only when the holding folder is cleared)"
    exit 0
}

$allowed = @(
    $hold
    "$local\Temp"
    "$local\CrashDumps"
    "$local\D3DSCache"
    "$local\Microsoft\Windows\WER"
    "$local\npm-cache\_cacache"
    "$local\pip\Cache"
    "$local\Yarn\Cache"
    "$local\NuGet\v3-cache"
) | ForEach-Object { [regex]::Escape($_) }
$l = [regex]::Escape($local)
$allowed += "$l\\(Google\\Chrome|Microsoft\\Edge|BraveSoftware\\Brave-Browser)\\User Data\\[^\\]+\\(Cache|Code Cache|GPUCache)"
$allowed += "$l\\Mozilla\\Firefox\\Profiles\\[^\\]+\\cache2"
if ($full -notmatch ('^(' + ($allowed -join '|') + ')(\\|$)')) { Deny "not a known cache folder: $full" }
if (-not (Test-Path -LiteralPath $full -PathType Container)) { Deny 'Cache mode needs a folder' }

# Claude Code keeps live session files here.
$keep = "$local\Temp\claude"
if ("$full\".StartsWith("$keep\", [StringComparison]::OrdinalIgnoreCase)) { Deny 'Claude session files are in use' }

$cutoff = (Get-Date).AddHours(-$OlderThanHours)
$files = 0; $bytes = [long]0; $recent = 0; $failed = 0
$dirs = New-Object 'System.Collections.Generic.List[string]'
$stack = New-Object 'System.Collections.Generic.Stack[string]'
$stack.Push($full)
while ($stack.Count) {
    $dir = $stack.Pop()
    try { $children = ([IO.DirectoryInfo]$dir).GetFileSystemInfos() } catch { $failed++; continue }
    foreach ($child in $children) {
        if ($child.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
        if ($child -is [IO.DirectoryInfo]) {
            if ($child.FullName -ne $keep) { $stack.Push($child.FullName); $dirs.Add($child.FullName) }
            continue
        }
        if ($OlderThanHours -gt 0 -and ($child.LastWriteTime -gt $cutoff -or $child.CreationTime -gt $cutoff)) { $recent++; continue }
        $size = $child.Length
        if ($Execute) {
            try {
                if ($child.IsReadOnly) { $child.IsReadOnly = $false }
                $child.Delete()
            } catch { $failed++; continue }
        }
        $files++; $bytes += $size
    }
}
# Recent empty folders may belong to a running program, so remove them only on a full clear.
if ($Execute -and $OlderThanHours -eq 0) {
    for ($i = $dirs.Count - 1; $i -ge 0; $i--) { try { [IO.Directory]::Delete($dirs[$i], $false) } catch { } }
}
$label = if ($Execute) { 'CLEARED' } else { 'PREVIEW' }
Write-Output ("{0}: {1} | files {2} | {3:N1} MB | recent files kept {4} | could not access {5}" -f $label, $full, $files, ($bytes / 1MB), $recent, $failed)
if ($failed) { exit 1 }
exit 0
