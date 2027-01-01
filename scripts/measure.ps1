<#
Read-only storage report for Windows. Changes nothing.
  -Root     measure one folder instead of the whole computer
  -Seconds  time limit for each disk
Sizes are space used on disk, and hard-linked files count once, so the total can be
compared with the used space Windows reports.
Sizes marked ">=" are incomplete because of the time limit or folders that could not be read.
#>
param([string]$Root, [ValidateRange(5, 600)][int]$Seconds = 480)
$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @'
using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.Win32.SafeHandles;
public class DeviceCleanerNode { public long Size; public bool Partial; public long Newest; }
public static class DeviceCleanerMeasure {
    public static ConcurrentDictionary<string, DeviceCleanerNode> Dirs = new ConcurrentDictionary<string, DeviceCleanerNode>(StringComparer.OrdinalIgnoreCase);
    public static ConcurrentDictionary<string, long> Files = new ConcurrentDictionary<string, long>(StringComparer.OrdinalIgnoreCase);
    public static ConcurrentDictionary<string, long> RootFiles = new ConcurrentDictionary<string, long>(StringComparer.OrdinalIgnoreCase);
    public static ConcurrentQueue<string> Denied = new ConcurrentQueue<string>();
    public static ConcurrentDictionary<string, DeviceCleanerNode> Caches = new ConcurrentDictionary<string, DeviceCleanerNode>(StringComparer.OrdinalIgnoreCase);
    public static bool TimedOut;
    // Cache-like names, looked for only in places where apps keep their data.
    static Regex cacheName = new Regex(@"^(?!(LocalCache|npm-cache|\.cache)$)(.*cache.*|Crashpad|CrashDumps|WER|logs?|te?mp|TempState)$", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
    // Folders that build tools recreate, looked for in projects but not inside installed tools.
    public static ConcurrentDictionary<string, DeviceCleanerNode> Builds = new ConcurrentDictionary<string, DeviceCleanerNode>(StringComparer.OrdinalIgnoreCase);
    static Regex buildName = new Regex(@"^(node_modules|\.venv|venv|\.next|\.nuxt|\.gradle|\.tox)$", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
    static Regex projectArea = new Regex(@"^[A-Z]:\\Users\\[^\\]+\\(?!AppData\\|\.)", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
    static Regex appArea = new Regex(@"^[A-Z]:\\(ProgramData\\|Users\\[^\\]+\\(AppData\\|\.)|Windows\\ServiceProfiles\\)", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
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

    public static DeviceCleanerNode Walk(string path, int depth) { return Walk(path, depth, false); }
    static DeviceCleanerNode Walk(string path, int depth, bool inCache) {
        long size = 0; int partial = 0; long newest = 0; object gate = new object();
        string leaf = path.Substring(path.LastIndexOf('\\') + 1);
        bool isCache = !inCache && cacheName.IsMatch(leaf) && appArea.IsMatch(path);
        bool isBuild = !inCache && buildName.IsMatch(leaf) && projectArea.IsMatch(path);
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
                                newest = Math.Max(newest, Marshal.ReadInt64(p, 24));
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
            var n = Walk(s, depth + 1, inCache || isCache || isBuild);
            lock (gate) { size += n.Size; newest = Math.Max(newest, n.Newest); if (n.Partial) partial = 1; }
        };
        if (depth < 4) Parallel.ForEach(subs, new ParallelOptions { MaxDegreeOfParallelism = 4 }, visit);
        else foreach (var s in subs) visit(s);
        var node = new DeviceCleanerNode { Size = size, Partial = partial == 1, Newest = newest };
        if (depth <= 5 || (depth <= 8 && size >= 100L * 1024 * 1024) || leaf == "DeliveryOptimization") Dirs[path] = node;
        if (isBuild) Builds[path] = node;
        if (isCache) Caches[path] = node;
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

function Show($path) { $n = $null; if ([DeviceCleanerMeasure]::Dirs.TryGetValue($path, [ref]$n)) { "$(Size $n)  $path" } }
. (Join-Path $PSScriptRoot 'cache-rules.ps1')
$mine = [Environment]::GetFolderPath('UserProfile')
$w = $env:SystemRoot
$children = @{}
foreach ($e in [DeviceCleanerMeasure]::Dirs.GetEnumerator()) {
    if ($e.Value.Size -lt 100MB) { continue }
    $parent = Split-Path $e.Key
    if (-not $parent) { continue }
    if (-not $children.ContainsKey($parent)) { $children[$parent] = New-Object Collections.ArrayList }
    [void]$children[$parent].Add($e)
}
function Tag([string]$path) {
    if (Test-KnownCache $path) { return 'SAFE' }
    if ($path -match ('^' + [regex]::Escape($w) + '(\\|$)')) { return 'WINDOWS' }
    if ($path -match '^[A-Z]:\\Program Files( \(x86\))?\\') { return 'APP' }
    if ($path -match ('^' + [regex]::Escape($mine) + '\\(Documents|Pictures|Music|Videos|Desktop|OneDrive[^\\]*)(\\|$)')) { return 'PERSONAL' }
    return 'LOOK UP'
}
function Tree([string]$path, [int]$levels, [int]$level) {
    foreach ($e in ($children[$path] | Where-Object { $_ } | Sort-Object { $_.Value.Size } -Descending | Select-Object -First 15)) {
        if ($e.Value.Size -lt 200MB) { continue }
        '{0}{1}  {2}  [{3}]' -f ('  ' * $level), (Size $e.Value), (Split-Path $e.Key -Leaf), (Tag $e.Key)
        if ($level -lt $levels) { Tree $e.Key $levels ($level + 1) }
    }
}
"`n## Level by level (200 MB or more)"
'SAFE: the cleaner can clear it. WINDOWS: only through Windows itself. APP: uninstall the app in Settings. PERSONAL: your files. LOOK UP: find out what it is first.'
foreach ($r in @($mine, $w, $env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:ProgramData)) {
    $n = $null
    if ($r -and [DeviceCleanerMeasure]::Dirs.TryGetValue($r, [ref]$n)) { "$(Size $n)  $r"; Tree $r $(if ($r -eq $mine) { 5 } else { 2 }) 1 }
}

"`n## Windows Update and system cleanup"
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
function Area($label, $path) {
    $n = $null
    if ([DeviceCleanerMeasure]::Dirs.TryGetValue($path, [ref]$n)) { "$(Size $n)  $label  ($path)" } elseif ($isAdmin -and -not [DeviceCleanerMeasure]::TimedOut) { "none  $label" } else { "not found, or not readable without administrator rights or more time  $label" }
}
Area 'Windows Update downloads' "$w\SoftwareDistribution\Download"
Area 'Delivery Optimization (update sharing) cache' "$w\ServiceProfiles\NetworkService\AppData\Local\Microsoft\Windows\DeliveryOptimization"
Area 'Previous Windows version' "$env:SystemDrive\Windows.old"
Area 'Windows upgrade files' "$env:SystemDrive\`$WINDOWS.~BT"
Area 'Installed update store, WinSxS' "$w\WinSxS"
Area 'Installer files, needed to repair or remove apps' "$w\Installer"
Area 'Windows temporary files' "$w\Temp"
Area 'Windows logs' "$w\Logs"
Area 'Hardware and driver crash reports' "$w\LiveKernelReports"
Area 'Small crash dumps' "$w\Minidump"
$dump = Get-Item -LiteralPath "$w\MEMORY.DMP" -ErrorAction SilentlyContinue
if ($dump) { '{0:N2} GB  Full crash dump  ({1})' -f ($dump.Length / 1GB), $dump.FullName }
Area 'Recycle Bin' "$env:SystemDrive\`$Recycle.Bin"
Area 'Restore points' "$env:SystemDrive\System Volume Information"
'The WinSxS size does not show how much of it can be cleaned. Only Windows can tell: see the optional check in the Windows guide.'

"`n## Cleanup commands this system supports (none were run)"
& (Join-Path $PSScriptRoot 'system-commands.ps1') -Mode List

"`n## Several versions side by side (200 MB or more together)"
'Older versions may be removable with the tool that installed them. Check which one is in use.'
[DeviceCleanerMeasure]::Dirs.GetEnumerator() | Where-Object { $_.Value.Size -ge 10MB -and $_.Key -match '\\(AppData|\.[^\\]+|Program Files[^\\]*)\\' -and $_.Key -notmatch '\\(WindowsApps|User Data|Packages)\\' -and (Split-Path $_.Key -Leaf) -match '(^|[-_v])\d+([._]\d+)*' -and (Split-Path $_.Key -Leaf) -notmatch '^[0-9a-f]{12,}$' } |
    Group-Object { (Split-Path $_.Key) + '\' + ((Split-Path $_.Key -Leaf) -replace '(^|[-_v])\d+([._]\d+)*.*$', '$1<version>') } |
    Where-Object { $_.Count -gt 1 -and $_.Name -match '<version>$' } |
    ForEach-Object { [pscustomobject]@{ Name = $_.Name; Sum = ($_.Group | ForEach-Object { $_.Value.Size } | Measure-Object -Sum).Sum; Items = ($_.Group | ForEach-Object { Split-Path $_.Key -Leaf } | Sort-Object | Select-Object -First 8) -join ', ' } } |
    Where-Object { $_.Sum -ge 200MB } | Sort-Object Sum -Descending | Select-Object -First 15 | ForEach-Object { '{0:N2} GB  {1}: {2}' -f ($_.Sum / 1GB), $_.Name, $_.Items }

"`n## Project build folders"
$builds = @([DeviceCleanerMeasure]::Builds.GetEnumerator() | Sort-Object { $_.Value.Size } -Descending)
'{0} folders, {1:N2} GB. Build tools can recreate them, but the project needs them to run. Ask for each project.' -f $builds.Count, (($builds | ForEach-Object { $_.Value.Size } | Measure-Object -Sum).Sum / 1GB)
$builds | Where-Object { $_.Value.Size -ge 50MB } | Select-Object -First 20 | ForEach-Object { "$(Size $_.Value)  $($_.Key)" }

"`n## Developer files and crash reports, checked one by one"
try { & (Join-Path $PSScriptRoot 'dev-clear.ps1') -Mode List } catch { "could not be checked: $($_.Exception.Message)" }

"`n## App data by app (100 MB or more, all users and ProgramData)"
$data = @([DeviceCleanerMeasure]::Dirs.GetEnumerator() | Where-Object { $_.Key -match '^[A-Z]:\\(Users\\[^\\]+\\AppData\\(Local|LocalLow|Roaming)|ProgramData)\\[^\\]+$' })
$packages = @([DeviceCleanerMeasure]::Dirs.GetEnumerator() | Where-Object { $_.Key -match '^[A-Z]:\\Users\\[^\\]+\\(AppData\\Local\\Packages\\[^\\]+|\.[^\\]+)$' })
$data + $packages | Where-Object { $_.Value.Size -ge 100MB } | Sort-Object { $_.Value.Size } -Descending | Select-Object -First 40 | ForEach-Object { "$(Size $_.Value)  $($_.Key)" }

"`n## Cache, temp and log folders inside apps (20 MB or more)"
$found = @([DeviceCleanerMeasure]::Caches.GetEnumerator() | Where-Object { $_.Value.Size -ge 20MB } | Sort-Object { $_.Value.Size } -Descending)
$safe = @($found | Where-Object { Test-KnownCache $_.Key }); $ask = @($found | Where-Object { -not (Test-KnownCache $_.Key) })
# The cleaner keeps Claude Code's session files, so do not count them as clearable.
$session = $null
if ([DeviceCleanerMeasure]::Dirs.TryGetValue("$mine\AppData\Local\Temp\claude", [ref]$session)) {
    $safe = @($safe | ForEach-Object {
        if ($_.Key -eq "$mine\AppData\Local\Temp") { [pscustomobject]@{ Key = $_.Key; Value = [pscustomobject]@{ Size = [Math]::Max([long]0, $_.Value.Size - $session.Size); Partial = $_.Value.Partial } } } else { $_ }
    })
}
function Total($list) { ($list | ForEach-Object { $_.Value.Size } | Measure-Object -Sum).Sum / 1GB }
'SAFE, the cleaner accepts these: {0} folders, {1:N2} GB. This is the complete safe total: it already includes Temp, browser, npm and pip caches. Files in Temp newer than 24 hours and caches of open apps will stay, so the real gain can be lower.' -f $safe.Count, (Total $safe)
$safe | ForEach-Object { "  $(Size $_.Value)  $($_.Key)" }
'CHECK FIRST, a cache-like name does not prove these are safe: {0} folders, {1:N2} GB' -f $ask.Count, (Total $ask)
$ask | Select-Object -First 50 | ForEach-Object { "  $(Size $_.Value)  $($_.Key)" }
$npx = $null
if ([DeviceCleanerMeasure]::Dirs.TryGetValue("$mine\AppData\Local\npm-cache", [ref]$npx)) { "NOT SAFE as a whole: $(Size $npx)  npm-cache. Only its _cacache folder can be cleared; _npx holds tools that may be running." }

"`n## Installed apps with a recorded size"
$keys = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall', 'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall'
# Read only the two values needed, because other values can be damaged.
$apps = @(Get-ChildItem $keys -ErrorAction SilentlyContinue | ForEach-Object {
    try { [pscustomobject]@{ DisplayName = [string]$_.GetValue('DisplayName'); Publisher = [string]$_.GetValue('Publisher'); EstimatedSize = [long]$_.GetValue('EstimatedSize', 0) } } catch { }
} | Where-Object { $_.DisplayName } | Sort-Object DisplayName -Unique)
"$($apps.Count) apps listed. Microsoft Store apps are not included. Largest:"
$apps | Where-Object { $_.EstimatedSize } | Sort-Object EstimatedSize -Descending | Select-Object -First 15 | ForEach-Object { '{0:N2} GB  {1}' -f ($_.EstimatedSize / 1MB), $_.DisplayName }

"`n## Possible leftovers of removed apps (30 MB or more, no file changed for 180 days, no matching installed app)"
$known = @($apps | ForEach-Object { $_.DisplayName; $_.Publisher })
$known += @(Get-ChildItem $env:ProgramFiles, ${env:ProgramFiles(x86)}, "$env:LOCALAPPDATA\Programs" -Directory -ErrorAction SilentlyContinue | ForEach-Object { $_.Name })
$known += @(Get-AppxPackage -ErrorAction SilentlyContinue | ForEach-Object { $_.Name })
$known = ($known | Where-Object { $_ } | ForEach-Object { ($_ -replace '[^A-Za-z0-9]', '').ToLower() }) -join '|'
$system = '^(Microsoft|Packages|Package Cache|Programs|Temp|Windows.*|Application Data|Comms|ConnectedDevicesPlatform|Publishers|VirtualStore|regid.*|ssh|USOShared|USOPrivate|SoftwareDistribution)$'
foreach ($e in ($data | Sort-Object { $_.Value.Size } -Descending)) {
    $name = Split-Path $e.Key -Leaf
    $plain = ($name -replace '[^A-Za-z0-9]', '').ToLower()
    if ($e.Value.Size -lt 30MB -or $e.Value.Partial -or $name -match $system -or $plain.Length -lt 3 -or $known.Contains($plain)) { continue }
    $newest = [DateTime]::FromFileTime($e.Value.Newest)
    if ($newest -lt (Get-Date).AddDays(-180)) { "$(Size $e.Value)  $($e.Key)  (last change $($newest.ToString('yyyy-MM-dd')))" }
}
