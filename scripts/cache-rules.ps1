# Shared by measure.ps1 and safe-clear.ps1, so the scan never calls a folder safe that the cleaner would refuse.
$cacheLocal = [Environment]::GetFolderPath('LocalApplicationData').TrimEnd('\')
$cacheRoaming = [Environment]::GetFolderPath('ApplicationData').TrimEnd('\')
$cacheFixed = '^(' + ((@('Temp', 'CrashDumps', 'D3DSCache', 'Microsoft\Windows\WER', 'npm-cache\_cacache', 'pip\Cache', 'Yarn\Cache', 'NuGet\v3-cache') |
    ForEach-Object { [regex]::Escape("$cacheLocal\$_") }) -join '|') + '|' + [regex]::Escape($cacheLocal) + '\\Mozilla\\Firefox\\Profiles\\[^\\]+\\cache2)(\\|$)'
$cacheBrowser = '^((' + [regex]::Escape($cacheLocal) + '|' + [regex]::Escape($cacheRoaming) + ')\\.+?)\\(Cache|Code Cache|GPUCache|DawnCache|DawnGraphiteCache|DawnWebGPUCache|CachedData|CachedExtensionVSIXs|Crashpad)(\\|$)'

function Test-KnownCache([string]$Full) {
    # Claude Code keeps live session files here.
    if ("$Full\".StartsWith("$cacheLocal\Temp\claude\", [StringComparison]::OrdinalIgnoreCase)) { return $false }
    if ($Full -match $cacheFixed) { return $true }
    # Browsers and apps built on Chromium (VS Code, Postman, Teams and others) share one layout.
    # Accept a cache only when the folder around it really is such a profile.
    if ($Full -match $cacheBrowser) {
        $base = $Matches[1]
        $layout = (Test-Path -LiteralPath "$base\Code Cache" -PathType Container) -or (Test-Path -LiteralPath "$base\GPUCache" -PathType Container)
        $settings = (Test-Path -LiteralPath "$base\Preferences" -PathType Leaf) -or (Test-Path -LiteralPath "$base\Local State" -PathType Leaf)
        return ($layout -and $settings)
    }
    return $false
}
