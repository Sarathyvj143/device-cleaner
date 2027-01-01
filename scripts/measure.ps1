<#
Read-only storage report for Windows. Changes nothing.
  -Root     measure one folder instead of the whole computer
  -Seconds  time limit for user folders; the rest of each disk gets half as long
Sizes marked ">=" are incomplete because of the time limit or folders that could not be read.
#>
param([string]$Root, [ValidateRange(5, 600)][int]$Seconds = 60)
$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @'
using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.IO;
using System.Threading;
using System.Threading.Tasks;
public class DeviceCleanerNode { public long Size; public bool Partial; }
public static class DeviceCleanerMeasure {
    public static ConcurrentDictionary<string, DeviceCleanerNode> Dirs = new ConcurrentDictionary<string, DeviceCleanerNode>(StringComparer.OrdinalIgnoreCase);
    public static ConcurrentDictionary<string, long> Files = new ConcurrentDictionary<string, long>(StringComparer.OrdinalIgnoreCase);
    public static ConcurrentQueue<string> Denied = new ConcurrentQueue<string>();
    static DateTime end;
    public static void Limit(int seconds) { end = DateTime.UtcNow.AddSeconds(seconds); }
    public static DeviceCleanerNode Walk(string path, int depth) {
        long size = 0; int partial = 0;
        var subs = new List<string>();
        if (DateTime.UtcNow > end) partial = 1;
        else try {
            foreach (var e in new DirectoryInfo(path).EnumerateFileSystemInfos()) {
                int a = (int)e.Attributes;
                if ((a & 0x400) != 0 && (a & 0x10) != 0) continue;          // link or junction
                var f = e as FileInfo;
                if (f == null) { subs.Add(e.FullName); continue; }
                if ((a & (0x400 | 0x1000 | 0x400000)) != 0) continue;       // link or cloud-only file
                size += f.Length;
                if (f.Length >= 100L * 1024 * 1024) Files[f.FullName] = f.Length;
            }
        } catch (UnauthorizedAccessException) { Denied.Enqueue(path); partial = 1; }
        catch (IOException) { Denied.Enqueue(path); partial = 1; }
        Action<string> visit = s => {
            var n = Walk(s, depth + 1);
            Interlocked.Add(ref size, n.Size);
            if (n.Partial) Interlocked.Exchange(ref partial, 1);
        };
        if (depth < 3) Parallel.ForEach(subs, new ParallelOptions { MaxDegreeOfParallelism = 3 }, visit);
        else foreach (var s in subs) visit(s);
        var node = new DeviceCleanerNode { Size = size, Partial = partial == 1 };
        if (depth <= 4) Dirs[path] = node;
        return node;
    }
}
'@
function Size($node) {
    if ($node.Partial -and $node.Size -eq 0) { return 'not measured' }
    '{0}{1:N2} GB' -f $(if ($node.Partial) { '>= ' } else { '' }), ($node.Size / 1GB)
}
function Walk([string]$p, [int]$depth) { [DeviceCleanerMeasure]::Walk($p, $depth) }
function Largest {
    "`n## Largest folders"
    [DeviceCleanerMeasure]::Dirs.GetEnumerator() | Sort-Object { $_.Value.Size } -Descending | Select-Object -First 30 | ForEach-Object { "$(Size $_.Value)  $($_.Key)" }
    "`n## Largest files (100 MB or more)"
    [DeviceCleanerMeasure]::Files.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 15 | ForEach-Object { '{0:N2} GB  {1}' -f ($_.Value / 1GB), $_.Key }
    $denied = [DeviceCleanerMeasure]::Denied.ToArray()
    "`n## Could not read: $($denied.Count) folders"
    $denied | Select-Object -First 15
}

if ($Root) {
    $full = (Get-Item -LiteralPath $Root -Force).FullName
    [DeviceCleanerMeasure]::Limit($Seconds)
    "Total: $(Size (Walk $full 0))  $full"
    Largest
    exit 0
}

$os = Get-CimInstance Win32_OperatingSystem
"# $($os.Caption) $($os.Version) $($os.OSArchitecture)"
"`n## Disks"
$disks = @(Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3')
foreach ($d in $disks) { '{0} size {1:N1} GB, free {2:N1} GB' -f $d.DeviceID, ($d.Size / 1GB), ($d.FreeSpace / 1GB) }

"`n## Known cache folders (this user)"
[DeviceCleanerMeasure]::Limit(15)
$l = $env:LOCALAPPDATA
$caches = @("$l\Temp", "$l\CrashDumps", "$l\Microsoft\Windows\WER", "$l\D3DSCache", "$l\npm-cache\_cacache", "$l\pip\Cache", "$l\Yarn\Cache", "$l\NuGet\v3-cache")
foreach ($b in 'Google\Chrome', 'Microsoft\Edge', 'BraveSoftware\Brave-Browser') {
    foreach ($c in 'Cache', 'Code Cache', 'GPUCache') { $caches += @(Get-Item "$l\$b\User Data\*\$c" -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName }) }
}
$caches += @(Get-Item "$l\Mozilla\Firefox\Profiles\*\cache2" -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })
foreach ($c in $caches) { if (Test-Path -LiteralPath $c) { $n = Walk $c 5; if ($n.Partial -or $n.Size -ge 10MB) { "$(Size $n)  $c" } } }
"(folders under 10 MB are not shown)"

"`n## User profiles"
[DeviceCleanerMeasure]::Limit($Seconds)
$users = Split-Path ([Environment]::GetFolderPath('UserProfile'))
$mine = [Environment]::GetFolderPath('UserProfile')
$profiles = @($mine) + @(Get-ChildItem -LiteralPath $users -Directory -Force | Where-Object { -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) -and $_.FullName -ne $mine } | ForEach-Object { $_.FullName })
foreach ($p in $profiles) { "$(Size (Walk $p 1))  $p" }

"`n## Top-level folders"
[DeviceCleanerMeasure]::Limit([int]($Seconds / 2))
foreach ($d in $disks) {
    Get-ChildItem -LiteralPath "$($d.DeviceID)\" -Directory -Force -ErrorAction SilentlyContinue |
        Where-Object { -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) -and $_.FullName -ne $users } |
        ForEach-Object { "$(Size (Walk $_.FullName 2))  $($_.FullName)" }
}
Largest

"`n## Installed apps with a recorded size"
$keys = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*'
$apps = @(Get-ItemProperty $keys -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName } | Sort-Object DisplayName -Unique)
"$($apps.Count) apps listed. Microsoft Store apps are not included. Largest:"
$apps | Where-Object { $_.EstimatedSize } | Sort-Object EstimatedSize -Descending | Select-Object -First 15 | ForEach-Object { '{0:N2} GB  {1}' -f ($_.EstimatedSize / 1MB), $_.DisplayName }
