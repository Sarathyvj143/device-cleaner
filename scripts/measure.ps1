<#
Read-only storage report for Windows. Changes nothing.
  -Root     measure one folder instead of the whole computer
  -Seconds  time limit for each disk
Sizes are space used on disk, and hard-linked files count once, so the total can be
compared with the used space Windows reports.
Sizes marked ">=" are incomplete because of the time limit or folders that could not be read.
#>
param([string]$Root, [ValidateRange(5, 600)][int]$Seconds = 300)
$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @'
using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.Win32.SafeHandles;
public class DeviceCleanerNode { public long Size; public bool Partial; }
public static class DeviceCleanerMeasure {
    public static ConcurrentDictionary<string, DeviceCleanerNode> Dirs = new ConcurrentDictionary<string, DeviceCleanerNode>(StringComparer.OrdinalIgnoreCase);
    public static ConcurrentDictionary<string, long> Files = new ConcurrentDictionary<string, long>(StringComparer.OrdinalIgnoreCase);
    public static ConcurrentDictionary<string, long> RootFiles = new ConcurrentDictionary<string, long>(StringComparer.OrdinalIgnoreCase);
    public static ConcurrentQueue<string> Denied = new ConcurrentQueue<string>();
    public static bool TimedOut;
    static HashSet<long>[] seen;
    static DateTime end;

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern SafeFileHandle CreateFileW(string name, uint access, uint share, IntPtr security, uint mode, uint flags, IntPtr template);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool GetFileInformationByHandleEx(SafeFileHandle handle, int kind, IntPtr buffer, int size);

    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool DeviceIoControl(SafeFileHandle handle, uint code, IntPtr input, int inputSize, IntPtr output, int outputSize, out int returned, IntPtr overlapped);

    // Size of the NTFS file index (MFT), or 0 if it cannot be read.
    public static long FileIndex(string drive) {
        using (var h = CreateFileW("\\\\.\\" + drive, 0x80000000, 7, IntPtr.Zero, 3, 0, IntPtr.Zero)) {
            if (h.IsInvalid) return 0;
            IntPtr buffer = Marshal.AllocHGlobal(128);
            try { int n; return DeviceIoControl(h, 0x90064, IntPtr.Zero, 0, buffer, 128, out n, IntPtr.Zero) && n >= 64 ? Marshal.ReadInt64(buffer, 56) : 0; }
            finally { Marshal.FreeHGlobal(buffer); }
        }
    }

    // Start a new measurement. Files are remembered so that hard links count once.
    public static void Begin(int seconds) {
        end = DateTime.UtcNow.AddSeconds(seconds);
        seen = new HashSet<long>[64];
        for (int i = 0; i < 64; i++) seen[i] = new HashSet<long>();
    }
    static bool First(long id) { var set = seen[(int)(id & 63)]; lock (set) return set.Add(id); }

    public static DeviceCleanerNode Walk(string path, int depth) {
        long size = 0; int partial = 0;
        var subs = new List<string>();
        string dir = path.EndsWith("\\") ? path : path + "\\";
        if (DateTime.UtcNow > end) { partial = 1; TimedOut = true; }
        else using (var h = CreateFileW("\\\\?\\" + dir, 1, 7, IntPtr.Zero, 3, 0x02000000, IntPtr.Zero)) {
            if (h.IsInvalid) { Denied.Enqueue(path); partial = 1; }
            else {
                const int Length = 65536;
                IntPtr buffer = Marshal.AllocHGlobal(Length);
                try {
                    while (GetFileInformationByHandleEx(h, 10, buffer, Length)) {     // FileIdBothDirectoryInfo
                        IntPtr p = buffer;
                        while (true) {
                            int next = Marshal.ReadInt32(p);
                            int a = Marshal.ReadInt32(p, 56);
                            string name = Marshal.PtrToStringUni(IntPtr.Add(p, 104), Marshal.ReadInt32(p, 60) / 2);
                            bool link = (a & 0x400) != 0 && (Marshal.ReadInt32(p, 64) & 0x20000000) != 0;
                            if (link || name == "." || name == "..") { }
                            else if ((a & 0x10) != 0) subs.Add(dir + name);
                            else if (First(Marshal.ReadInt64(p, 96))) {
                                long bytes = Marshal.ReadInt64(p, 48);                 // space used on disk
                                size += bytes;
                                if (bytes >= 100L * 1024 * 1024) Files[dir + name] = bytes;
                                if (depth == 0) RootFiles[dir + name] = bytes;
                            }
                            if (next == 0) break;
                            p = IntPtr.Add(p, next);
                        }
                    }
                    int error = Marshal.GetLastWin32Error();
                    if (error != 18 && error != 2) { Denied.Enqueue(path); partial = 1; }
                } finally { Marshal.FreeHGlobal(buffer); }
            }
        }
        Action<string> visit = s => {
            var n = Walk(s, depth + 1);
            Interlocked.Add(ref size, n.Size);
            if (n.Partial) Interlocked.Exchange(ref partial, 1);
        };
        if (depth < 4) Parallel.ForEach(subs, new ParallelOptions { MaxDegreeOfParallelism = 4 }, visit);
        else foreach (var s in subs) visit(s);
        var node = new DeviceCleanerNode { Size = size, Partial = partial == 1 };
        if (depth <= 5) Dirs[path] = node;
        return node;
    }
}
'@
function Size($node) {
    if ($node.Partial -and $node.Size -eq 0) { return 'not measured' }
    '{0}{1:N2} GB' -f $(if ($node.Partial) { '>= ' } else { '' }), ($node.Size / 1GB)
}
function Walk([string]$p, [int]$depth) { [DeviceCleanerMeasure]::Walk($p, $depth) }
function Used([string]$drive) { [long](Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$drive'" | ForEach-Object { $_.Size - $_.FreeSpace }) }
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
    [DeviceCleanerMeasure]::Begin($Seconds)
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
[DeviceCleanerMeasure]::Begin(15)
$l = $env:LOCALAPPDATA
$caches = @("$l\Temp", "$l\CrashDumps", "$l\Microsoft\Windows\WER", "$l\D3DSCache", "$l\npm-cache\_cacache", "$l\pip\Cache", "$l\Yarn\Cache", "$l\NuGet\v3-cache")
foreach ($b in 'Google\Chrome', 'Microsoft\Edge', 'BraveSoftware\Brave-Browser') {
    foreach ($c in 'Cache', 'Code Cache', 'GPUCache') { $caches += @(Get-Item "$l\$b\User Data\*\$c" -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName }) }
}
$caches += @(Get-Item "$l\Mozilla\Firefox\Profiles\*\cache2" -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })
foreach ($c in $caches) { if (Test-Path -LiteralPath $c) { $n = Walk $c 5; if ($n.Partial -or $n.Size -ge 10MB) { "$(Size $n)  $c" } } }
"(folders under 10 MB are not shown)"

foreach ($d in $disks) {
    $letter = $d.DeviceID
    [DeviceCleanerMeasure]::Begin($Seconds)
    $usedBefore = Used $letter
    $total = Walk "$letter\" 0
    $used = Used $letter
    $index = [DeviceCleanerMeasure]::FileIndex($letter)
    $sum = $total.Size + $index
    $entries = @([DeviceCleanerMeasure]::Dirs.GetEnumerator() | Where-Object { $_.Key -match ('^' + [regex]::Escape($letter) + '\\[^\\]+$') } | ForEach-Object { [pscustomobject]@{ Name = $_.Key; Node = $_.Value } })
    $entries += @([DeviceCleanerMeasure]::RootFiles.GetEnumerator() | Where-Object { $_.Key.StartsWith($letter) } | ForEach-Object { [pscustomobject]@{ Name = $_.Key; Node = [pscustomobject]@{ Size = $_.Value; Partial = $false } } })
    "`n## Where the space on $letter is (adds up to the used space)"
    $small = [long]0
    foreach ($e in ($entries | Sort-Object { $_.Node.Size } -Descending)) {
        if ($e.Node.Size -ge 50MB -or ($e.Node.Partial -and $e.Node.Size -eq 0)) { "$(Size $e.Node)  $($e.Name)" } else { $small += $e.Node.Size }
    }
    '{0:N2} GB  (everything smaller)' -f ($small / 1GB)
    if ($index) { '{0:N2} GB  (NTFS file index)' -f ($index / 1GB) }
    '{0:N2} GB  MEASURED TOTAL' -f ($sum / 1GB)
    '{0:N2} GB  USED, according to Windows (before the scan: {1:N2} GB)' -f ($used / 1GB), ($usedBefore / 1GB)
    '{0:N2} GB  DIFFERENCE ({1:N1}% of used space explained)' -f (($used - $sum) / 1GB), $(if ($used) { 100 * $sum / $used } else { 100 })
}
if ([DeviceCleanerMeasure]::TimedOut) { "INCOMPLETE: the time limit was reached. Run again with a larger -Seconds value." }

"`n## User profiles (10 MB or more)"
$users = Split-Path ([Environment]::GetFolderPath('UserProfile'))
[DeviceCleanerMeasure]::Dirs.GetEnumerator() | Where-Object { (Split-Path $_.Key) -eq $users -and ($_.Value.Partial -or $_.Value.Size -ge 10MB) } | Sort-Object { $_.Value.Size } -Descending | ForEach-Object { "$(Size $_.Value)  $($_.Key)" }
Largest

"`n## Installed apps with a recorded size"
$keys = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall', 'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall'
# Read only the two values needed, because other values can be damaged.
$apps = @(Get-ChildItem $keys -ErrorAction SilentlyContinue | ForEach-Object {
    try { [pscustomobject]@{ DisplayName = [string]$_.GetValue('DisplayName'); EstimatedSize = [long]$_.GetValue('EstimatedSize', 0) } } catch { }
} | Where-Object { $_.DisplayName } | Sort-Object DisplayName -Unique)
"$($apps.Count) apps listed. Microsoft Store apps are not included. Largest:"
$apps | Where-Object { $_.EstimatedSize } | Sort-Object EstimatedSize -Descending | Select-Object -First 15 | ForEach-Object { '{0:N2} GB  {1}' -f ($_.EstimatedSize / 1MB), $_.DisplayName }
