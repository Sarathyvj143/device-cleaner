# Uses only its own new folders inside Temp and Downloads, and removes them afterwards.
$script = Join-Path $PSScriptRoot '..\scripts\safe-clear.ps1'
$id = 'device-cleaner-test-' + [guid]::NewGuid().ToString('N')
$userHome = [Environment]::GetFolderPath('UserProfile')
$box = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) "Temp\$id"
$outside = Join-Path $userHome $id
$dl = Join-Path $userHome "Downloads\$id.txt"
$bad = 0
function Check($name, $ok) { if ($ok) { "ok   $name" } else { "FAIL $name"; $script:bad++ } }
function Run { $script:out = & powershell -NoProfile -ExecutionPolicy Bypass -File $script @args; $script:code = $LASTEXITCODE }
try {
    New-Item -ItemType Directory "$box\sub", $outside | Out-Null
    'old' | Set-Content "$box\sub\old.txt"; 'new' | Set-Content "$box\new.txt"; 'keep' | Set-Content "$outside\keep.txt"; 'dl' | Set-Content $dl
    $old = (Get-Date).AddDays(-5)
    foreach ($f in "$box\sub\old.txt", "$outside\keep.txt") { $i = Get-Item $f; $i.CreationTime = $old; $i.LastWriteTime = $old }
    (Get-Item "$box\sub\old.txt").IsReadOnly = $true
    cmd /c mklink /J "$box\link" "$outside" | Out-Null

    $refuse = @("$env:SystemDrive\", "$env:SystemRoot\System32", $env:ProgramFiles, $userHome, "$userHome\Documents", "$userHome\.ssh",
        $outside, "$box\..\..\..", "$box\link", 'relative\path', '\\localhost\c$\Windows\Temp', "$box\*", "$env:LOCALAPPDATA\Temp\claude",
        "$env:LOCALAPPDATA\Microsoft\Windows\INetCache", "$env:SystemRoot\Temp")
    foreach ($p in $refuse) { if ($p -match '^[A-Z]:' -and $p -notmatch '\*' -and -not (Test-Path $p)) { continue }; Run -Mode Cache -Path $p; Check "refuses $p" ($code -eq 2) }
    Run -Mode Hold -Path "$outside\keep.txt"; Check 'hold refuses items outside Downloads' ($code -eq 2)
    Run -Mode Hold -Path (Join-Path $userHome 'Downloads'); Check 'hold refuses Downloads itself' ($code -eq 2)

    Run -Mode Cache -Path $box; Check 'preview deletes nothing' ($code -eq 0 -and (Test-Path "$box\sub\old.txt"))
    Run -Mode Cache -Path $box -Execute
    Check 'clears old files, even read-only' (-not (Test-Path "$box\sub\old.txt"))
    Check 'keeps recent files' (Test-Path "$box\new.txt")
    Run -Mode Cache -Path $box -OlderThanHours 0 -Execute
    Check 'full clear removes the rest' (-not (Test-Path "$box\new.txt") -and -not (Test-Path "$box\sub"))
    Check 'never follows links' (Test-Path "$outside\keep.txt")

    Run -Mode Hold -Path $dl; Check 'hold preview moves nothing' (Test-Path $dl)
    Run -Mode Hold -Path $dl -Execute
    $held = Get-ChildItem "$userHome\device-cleaner-trash" -Recurse -Filter "$id.txt"
    Check 'hold moves the item and keeps it' (-not (Test-Path $dl) -and @($held).Count -eq 1)
} finally {
    if (Test-Path "$box\link") { [IO.Directory]::Delete("$box\link", $false) }
    Remove-Item -LiteralPath $box, $outside -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $dl -ErrorAction SilentlyContinue
    if ($held) { Remove-Item -LiteralPath $held.FullName; [IO.Directory]::Delete($held.DirectoryName, $false) }
}
"$bad failed"; exit [int]($bad -gt 0)
