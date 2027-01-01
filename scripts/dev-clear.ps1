<#
Checks developer files on Windows and removes one item that passes every check.
Covers project build folders, old Node.js versions (nvm), Playwright browsers, Visual Studio
setup files in Temp, unfinished VS Code extensions and Windows crash reports.

  -Mode List                  show each item as REMOVABLE or KEEP, with the reason
  -Mode Remove -Path <item>   check one item again and preview; add -Execute to delete it

Exit codes: 0 done, 1 only partly removed, 2 refused
#>
param(
    [ValidateSet('List', 'Remove')][string]$Mode = 'List',
    [string]$Path,
    [switch]$Execute
)
$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
function Deny([string]$Reason) { Write-Output "REFUSED: $Reason"; exit 2 }
$userHome = [Environment]::GetFolderPath('UserProfile').TrimEnd('\')
$local = [Environment]::GetFolderPath('LocalApplicationData').TrimEnd('\')
$w = $env:SystemRoot.TrimEnd('\')
if (-not $userHome -or -not $local) { Deny 'could not identify the user folders' }
$nvm = if ($env:NVM_HOME) { $env:NVM_HOME.TrimEnd('\') } else { "$local\nvm" }
$browsers = if ($env:PLAYWRIGHT_BROWSERS_PATH -match '^[A-Za-z]:\\') { $env:PLAYWRIGHT_BROWSERS_PATH.TrimEnd('\') } else { "$local\ms-playwright" }
$suffix = '.device-cleaner-removing'

if (-not ('DeviceCleanerFind' -as [type])) {
    Add-Type -TypeDefinition @'
using System; using System.Collections.Concurrent; using System.Collections.Generic; using System.IO; using System.Linq; using System.Threading;
public static class DeviceCleanerFind {
    public static bool Complete;
    // Full paths of files and folders with one of the names. Links are not followed.
    public static List<string> Names(string root, string[] names, int seconds) {
        var wanted = new HashSet<string>(names, StringComparer.OrdinalIgnoreCase);
        var found = new ConcurrentBag<string>(); var work = new ConcurrentStack<string>(); var end = DateTime.UtcNow.AddSeconds(seconds);
        int open = 1, late = 0; work.Push(root);
        var threads = Enumerable.Range(0, Math.Max(2, Math.Min(8, Environment.ProcessorCount))).Select(i => new Thread(() => {
            string dir;
            while (Volatile.Read(ref open) > 0) {
                if (DateTime.UtcNow > end) { Interlocked.Exchange(ref late, 1); return; }
                if (!work.TryPop(out dir)) { Thread.Sleep(1); continue; }
                try {
                    foreach (var e in new DirectoryInfo(dir).EnumerateFileSystemInfos()) {
                        if ((e.Attributes & FileAttributes.ReparsePoint) != 0) continue;
                        if (wanted.Contains(e.Name)) found.Add(Path.Combine(dir, e.Name));
                        if ((e.Attributes & FileAttributes.Directory) != 0) { Interlocked.Increment(ref open); work.Push(Path.Combine(dir, e.Name)); }
                    }
                } catch (UnauthorizedAccessException) { } catch (IOException) { } catch (System.Security.SecurityException) { }
                Interlocked.Decrement(ref open);
            }
        })).ToList();
        threads.ForEach(t => t.Start()); threads.ForEach(t => t.Join());
        Complete = late == 0;
        return found.OrderBy(x => x, StringComparer.OrdinalIgnoreCase).ToList();
    }
}
'@
}

$script:search = $null
function Search {
    if ($null -eq $script:search) {
        $script:search = @([DeviceCleanerFind]::Names($userHome, @('.nvmrc', '.node-version', 'browsers.json', 'Cargo.toml', 'node_modules', '.venv', 'venv', '.next', '.nuxt'), 180))
        $script:searchComplete = [DeviceCleanerFind]::Complete
    }
    $script:search
}
# This script and the programs that started it have the path in their command line, so leave them out.
$processes = @(Get-CimInstance Win32_Process)
$self = @{}; $id = $PID
while ($id -and -not $self.ContainsKey([int]$id)) { $self[[int]$id] = 1; $id = ($processes | Where-Object { $_.ProcessId -eq $id } | Select-Object -First 1).ParentProcessId }
$processes = @($processes | Where-Object { -not $self.ContainsKey([int]$_.ProcessId) })
function Running([string]$Folder) {
    ($processes | Where-Object { "$($_.ExecutablePath) $($_.CommandLine)".Replace('/', '\').IndexOf("$Folder\", [StringComparison]::OrdinalIgnoreCase) -ge 0 } | Select-Object -First 1).Name
}
function Result([string]$Kind, [bool]$Ok, [string]$Why) { [pscustomobject]@{ Kind = $Kind; Ok = $Ok; Why = $Why } }

function Test-Build([string]$Full, [string]$Leaf, [string]$Parent) {
    $kind = 'build folder'
    if ("$Parent\" -match '\\(node_modules|\.git)\\') { return Result $kind $false 'it is inside another package' }
    $up = @(); $d = $Parent
    while ($d.Length -gt $userHome.Length) { $up += $d; $d = Split-Path $d }
    if (-not $up) { return Result $kind $false 'it is not in a project folder' }
    if ($Leaf -match 'venv$') {
        if (-not (Test-Path -LiteralPath "$Full\pyvenv.cfg")) { return Result $kind $false 'it is not a Python environment' }
        $list = Get-ChildItem -LiteralPath $Parent -Force -File | Where-Object { $_.Name -match '^(requirements.*\.txt|pyproject\.toml|Pipfile|uv\.lock|poetry\.lock|environment\.ya?ml)$' } | Select-Object -First 1
        if (-not $list) { return Result $kind $false 'no list of its packages, so it could not be reinstalled' }
        $how = "reinstall from $($list.Name)"
    } else {
        if (-not (Test-Path -LiteralPath "$Parent\package.json")) { return Result $kind $false 'no package.json next to it' }
        $how = 'rebuilt by the project'
        if ($Leaf -eq 'node_modules') {
            $lock = foreach ($d in $up) { foreach ($n in 'package-lock.json', 'npm-shrinkwrap.json', 'pnpm-lock.yaml', 'yarn.lock', 'bun.lock', 'bun.lockb') { if (Test-Path -LiteralPath "$d\$n") { $n } } }
            if (-not $lock) { return Result $kind $false 'no lock file, so a reinstall could bring different versions' }
            $how = "reinstall from $(@($lock)[0])"
        }
    }
    $busy = Running $Parent
    if ($busy) { return Result $kind $false "the project is running: $busy" }
    if ($up | Where-Object { Test-Path -LiteralPath "$_\.git" }) {
        if (-not (Get-Command git.exe -ErrorAction SilentlyContinue)) { return Result $kind $false 'could not check whether git keeps files in it' }
        $ErrorActionPreference = 'Continue'
        $tracked = @(& git.exe -c core.fsmonitor=false -C $Parent ls-files -- $Leaf 2>$null); $code = $LASTEXITCODE
        $ErrorActionPreference = 'Stop'
        if ($code) { return Result $kind $false 'could not check whether git keeps files in it' }
        if ($tracked.Count) { return Result $kind $false "git keeps $($tracked.Count) files in it" }
    }
    Result $kind $true $how
}

function Test-Node([string]$Full, [string]$Version) {
    $kind = 'Node.js version'
    if (-not (Test-Path -LiteralPath "$Full\node.exe")) { return Result $kind $false 'no node.exe in it' }
    $links = @($env:NVM_SYMLINK, 'C:\nvm4w\nodejs', "$env:ProgramFiles\nodejs") | Where-Object { $_ }
    foreach ($l in $links) { $t = (Get-Item -LiteralPath $l -Force -ErrorAction SilentlyContinue).Target; if ($t -and "$t".TrimEnd('\') -eq $Full) { return Result $kind $false 'it is the version in use' } }
    $busy = Running $Full
    if ($busy) { return Result $kind $false 'a program is running from it' }
    foreach ($f in (Search | Where-Object { $_ -match '\\\.(nvmrc|node-version)$' -and $_ -notmatch '\\node_modules\\' })) {
        $ask = "$(Get-Content -LiteralPath $f -TotalCount 1)".Trim().TrimStart('v')
        if (-not $ask) { continue }
        if ($ask -notmatch '^\d+(\.\d+)*$') { return Result $kind $false "a project asks for '$ask', so check which version that is: $f" }
        if ("$Version.".StartsWith("$ask.")) { return Result $kind $false "a project asks for it: $f" }
    }
    if (-not $script:searchComplete) { return Result $kind $false 'not every project could be checked in time' }
    $tools = @(Get-ChildItem -LiteralPath "$Full\node_modules" -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -notmatch '^(npm|corepack|\..*)$' } | ForEach-Object { $_.Name })
    Result $kind $true "no project in your user folder asks for it$(if ($tools) { '. These tools go with it: ' + ($tools -join ', ') })"
}

function Test-Browser([string]$Full, [string]$Name, [string]$Revision) {
    $kind = 'Playwright browser'
    if (Running $Full) { return Result $kind $false 'it is running' }
    $newest = Get-ChildItem -LiteralPath (Split-Path $Full) -Directory | Where-Object { $_.Name -match "^$Name-(\d+)$" } | ForEach-Object { [int]$Matches[1] } | Sort-Object | Select-Object -Last 1
    if ([int]$Revision -ge $newest) { return Result $kind $false 'it is the newest one' }
    foreach ($f in (Search | Where-Object { $_ -match '\\browsers\.json$' })) {
        try { $need = (Get-Content -LiteralPath $f -Raw | ConvertFrom-Json).browsers } catch { continue }
        if ($need | Where-Object { $_ -and "$($_.name)".Replace('-', '_') -eq $Name -and "$($_.revision)" -eq $Revision }) { return Result $kind $false "a tool needs it: $(Split-Path $f)" }
    }
    if (-not $script:searchComplete) { return Result $kind $false 'not every tool could be checked in time' }
    Result $kind $true 'no installed tool needs it. A project that does can run: npx playwright install'
}

function Test-Setup([string]$Full) {
    $kind = 'Visual Studio setup files'
    if ($processes | Where-Object { $_.Name -match '^(BackgroundDownload|devenv|vs_.*)\.exe$' -or $_.ExecutablePath -like '*Microsoft Visual Studio\Installer*' }) { return Result $kind $false 'Visual Studio or its installer is running' }
    $files = @(Get-ChildItem -LiteralPath $Full -Recurse -Force -File)
    $odd = @($files | Where-Object { $_.Extension -notin '.vsix', '.cab', '.msi', '.msu', '.exe', '.zip', '.ps1', '.json', '.nupkg' })
    if ($odd.Count) { return Result $kind $false "it also holds other files, such as $($odd[0].Name)" }
    Result $kind $true 'downloaded setup packages. A waiting update downloads them again'
}

# Says what an item is and whether it can go. Returns nothing for any path it does not know.
function Get-Verdict([string]$Full) {
    $parent = Split-Path $Full; $leaf = (Split-Path $Full -Leaf) -replace ([regex]::Escape($suffix) + '$')
    if ($Full -match ('^' + [regex]::Escape($w) + '\\(MEMORY\.DMP|Minidump\\[^\\]+\.dmp|LiveKernelReports\\([^\\]+\\)?[^\\]+\.dmp)$')) { return Result 'Windows crash report' $true 'useful only for investigating that crash. Needs administrator rights' }
    if (-not (Test-Path -LiteralPath $Full -PathType Container)) { return }
    if ($parent -eq $nvm -and $leaf -match '^v(\d+\.\d+\.\d+)$') { return Test-Node $Full $Matches[1] }
    if ($parent -eq $browsers -and $leaf -match '^(chromium|chromium_headless_shell|firefox|webkit)-(\d+)$') { return Test-Browser $Full $Matches[1] $Matches[2] }
    if ($parent -eq "$local\Temp" -and $leaf -ne 'claude' -and @(Get-ChildItem -LiteralPath $Full -Directory -Force | Where-Object { $_.Name -match '^Microsoft\.(VisualStudio|VisualCpp|VC|Build)\.' }).Count -ge 3) { return Test-Setup $Full }
    if ($parent -match ('^' + [regex]::Escape($userHome) + '\\\.(vscode|cursor)\\extensions$') -and $leaf -match '^\.[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$') {
        if ((Get-Item -LiteralPath $Full -Force).LastWriteTime -gt (Get-Date).AddDays(-1)) { return Result 'unfinished extension' $false 'it is less than a day old' }
        if (Running $Full) { return Result 'unfinished extension' $false 'a program is running from it' }
        return Result 'unfinished extension' $true 'left behind by an extension update'
    }
    if ($leaf -match '^(node_modules|\.venv|venv|\.next|\.nuxt)$' -and "$Full\".StartsWith("$userHome\", [StringComparison]::OrdinalIgnoreCase) -and $Full.Substring($userHome.Length) -notmatch '^\\(AppData|\.[^\\]+)\\') { return Test-Build $Full $leaf $parent }
}

if ($Mode -eq 'List') {
    $measured = 'DeviceCleanerMeasure' -as [type]
    $items = @(Search | Where-Object { (Split-Path $_ -Leaf) -match '^(node_modules|\.venv|venv|\.next|\.nuxt)$' -and $_.Substring($userHome.Length) -notmatch '^\\(AppData|\.[^\\]+)\\' -and (Split-Path $_) -notmatch '\\(node_modules|\.venv|venv|\.next|\.nuxt)(\\|$)' })
    foreach ($d in $nvm, $browsers, "$local\Temp", "$userHome\.vscode\extensions", "$userHome\.cursor\extensions") { if (Test-Path -LiteralPath $d) { $items += @(Get-ChildItem -LiteralPath $d -Directory -Force -ErrorAction SilentlyContinue | Where-Object { -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) } | ForEach-Object { $_.FullName }) } }
    $items += @(Get-ChildItem "$w\LiveKernelReports", "$w\Minidump" -Recurse -File -Filter *.dmp -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })
    if (Test-Path "$w\MEMORY.DMP") { $items += "$w\MEMORY.DMP" }
    $rows = foreach ($i in $items) {
        try { $v = Get-Verdict $i } catch { $v = Result 'item' $false 'could not be checked' }
        if (-not $v) { continue }
        $n = $null; $size = -1
        if (Test-Path -LiteralPath $i -PathType Leaf) { $size = (Get-Item -LiteralPath $i -Force).Length } elseif ($measured -and $measured::Dirs.TryGetValue($i, [ref]$n)) { $size = $n.Size }
        [pscustomobject]@{ Size = $size; Text = '{0}  {1}  {2}  {3}  ({4})' -f $(if ($v.Ok) { 'REMOVABLE' } else { 'KEEP' }), $(if ($size -ge 0) { '{0:N2} GB' -f ($size / 1GB) } else { 'not measured' }), $v.Kind, $i, $v.Why }
    }
    "$(@($rows).Count) items checked. Nothing was deleted. Each one still needs the user's yes."
    $rows | Sort-Object Size -Descending | Select-Object -First 60 | ForEach-Object { $_.Text }
    if (Test-Path "$userHome\.rustup") {
        $cargo = @(Search | Where-Object { $_ -match '\\Cargo\.toml$' -and $_.Substring($userHome.Length) -notmatch '\\(AppData|node_modules|\.[^\\]+)\\' })
        if ($cargo) { "KEEP  Rust  $userHome\.rustup  (projects use it: $(($cargo | Select-Object -First 3) -join ', '))" } else { "ASK  Rust  $userHome\.rustup  (no project in your user folder uses it. The user can run: rustup self uninstall)" }
    }
    if (-not $script:searchComplete) { 'INCOMPLETE: the search of the user folder ran out of time.' }
    exit 0
}

if (-not $Path -or $Path -match '[*?<>|"%]') { Deny 'give one full path without wildcards or special characters' }
if ($Path -notmatch '^[A-Za-z]:[\\/]' -or $Path.Substring(2).Contains(':')) { Deny 'use a full local path such as C:\folder' }
$full = [IO.Path]::GetFullPath($Path).TrimEnd('\')
if (-not (Test-Path -LiteralPath $full)) { Deny "not found: $full" }
$item = Get-Item -LiteralPath $full -Force
while ($item) {
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { Deny "path goes through a link: $($item.FullName)" }
    $item = if ($item -is [IO.FileInfo]) { $item.Directory } else { $item.Parent }
}
$v = Get-Verdict $full
if (-not $v) { Deny "not an item this script can remove: $full" }
if (-not $v.Ok) { Deny "$($v.Kind): $($v.Why)" }
if (-not $Execute) { Write-Output "PREVIEW: would delete $($v.Kind) $full ($($v.Why))"; exit 0 }

$drive = New-Object IO.DriveInfo $full.Substring(0, 2)
$before = $drive.AvailableFreeSpace
if (Test-Path -LiteralPath $full -PathType Leaf) {
    try { [IO.File]::Delete($full) } catch { Deny "could not delete it: $($_.Exception.InnerException.Message)" }
    $target = $full
} else {
    # Windows refuses to rename a folder with open files, so this also proves nothing is using it.
    $target = if ($full.EndsWith($suffix)) { $full } else { "$full$suffix" }
    if ($target -ne $full) { try { [IO.Directory]::Move($full, $target) } catch { Deny 'a program has files open in it' } }
    # rd removes links inside the folder without touching what they point to.
    $ErrorActionPreference = 'Continue'
    & $env:ComSpec /d /c "rd /s /q ""\\?\$target""" 2>$null
}
if (Test-Path -LiteralPath $target) { Write-Output "PARTLY REMOVED: the rest is in $target"; exit 1 }
'DELETED: {0} {1} | free space {2:N2} GB before, {3:N2} GB after' -f $v.Kind, $full, ($before / 1GB), ($drive.AvailableFreeSpace / 1GB)
exit 0
