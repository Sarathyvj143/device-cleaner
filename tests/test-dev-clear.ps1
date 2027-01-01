# Uses only its own new folders, and points nvm and Playwright at them. Removes them afterwards.
$script = Join-Path $PSScriptRoot '..\scripts\dev-clear.ps1'
$id = 'device-cleaner-test-' + [guid]::NewGuid().ToString('N')
$userHome = [Environment]::GetFolderPath('UserProfile')
$box = Join-Path $userHome $id
$temp = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) "Temp\$id"
$oldNvm = $env:NVM_HOME; $oldLink = $env:NVM_SYMLINK; $oldPw = $env:PLAYWRIGHT_BROWSERS_PATH
$bad = 0
function Check($name, $ok) { if ($ok) { "ok   $name" } else { "FAIL $name | $($script:out)"; $script:bad++ } }
function Run { $script:out = (& powershell -NoProfile -ExecutionPolicy Bypass -File $script @args) -join "`n"; $script:code = $LASTEXITCODE }
function Refuses($name, $path, $reason) { Run -Mode Remove -Path $path -Execute; Check $name ($code -eq 2 -and $out -match $reason -and (Test-Path -LiteralPath $path)) }
function New-Project($name, $files) { $p = "$box\$name"; New-Item -ItemType Directory "$p\node_modules\a" -Force | Out-Null; 'x' | Set-Content "$p\node_modules\a\i.js"; foreach ($f in $files) { '{}' | Set-Content "$p\$f" }; $p }
try {
    # Build folders
    $good = New-Project "it's good" 'package.json', 'package-lock.json', 'code.js'
    New-Item -ItemType Directory "$box\outside" | Out-Null; 'keep' | Set-Content "$box\outside\keep.txt"
    cmd /c mklink /J "$good\node_modules\link" "$box\outside" | Out-Null
    Run -Mode Remove -Path "$good\node_modules"; Check 'preview deletes nothing' ($code -eq 0 -and $out -match 'PREVIEW' -and (Test-Path "$good\node_modules\a\i.js"))
    $held = [IO.File]::Open("$good\node_modules\a\i.js", 'Open', 'Read', 'None')
    Refuses 'refuses a folder with open files' "$good\node_modules" 'open'
    $held.Close()
    Run -Mode Remove -Path "$good\node_modules" -Execute
    Check 'removes a reinstallable build folder' ($code -eq 0 -and $out -match 'DELETED' -and -not (Test-Path "$good\node_modules") -and -not (Test-Path "$good\node_modules.device-cleaner-removing"))
    Check 'keeps the code and what links point to' ((Test-Path "$good\code.js") -and (Test-Path "$good\package.json") -and (Test-Path "$box\outside\keep.txt"))
    $p = New-Project 'nolock' 'package.json'; Refuses 'refuses without a lock file' "$p\node_modules" 'lock file'
    $p = New-Project 'nopackage' 'package-lock.json'; Refuses 'refuses without package.json' "$p\node_modules" 'package\.json'
    New-Item -ItemType Directory "$p\node_modules\b\node_modules" | Out-Null; '{}' | Set-Content "$p\node_modules\b\package.json"; Refuses 'refuses a nested folder' "$p\node_modules\b\node_modules" 'inside another'
    $p = New-Project 'running' 'package.json', 'package-lock.json'
    $job = Start-Process powershell -ArgumentList '-NoProfile', '-Command', "`"Start-Sleep 60 # $p\server.js`"" -WindowStyle Hidden -PassThru
    Start-Sleep 2; Refuses 'refuses a running project' "$p\node_modules" 'running'; Stop-Process -Id $job.Id -Force
    if (Get-Command git.exe -ErrorAction SilentlyContinue) {
        $p = New-Project 'tracked' 'package.json', 'package-lock.json'
        cmd /c "git -C `"$p`" init -q 2>nul & git -C `"$p`" add -f node_modules 2>nul"; Refuses 'refuses files kept in git' "$p\node_modules" 'git keeps'
    }
    New-Item -ItemType Directory "$box\py\.venv", "$box\py2\.venv" | Out-Null; 'x' | Set-Content "$box\py\.venv\pyvenv.cfg"; 'x' | Set-Content "$box\py2\.venv\pyvenv.cfg"; 'x' | Set-Content "$box\py2\requirements.txt"
    Refuses 'refuses a Python environment without a package list' "$box\py\.venv" 'no list'
    Run -Mode Remove -Path "$box\py2\.venv" -Execute; Check 'removes a Python environment with a list' ($code -eq 0 -and -not (Test-Path "$box\py2\.venv"))
    Refuses 'refuses project code' $good 'not an item'
    Refuses 'refuses a path through a link' (New-Item -ItemType Junction -Path "$box\j" -Target "$box\nolock").FullName 'link'
    foreach ($x in "$userHome\Documents", "$env:SystemRoot\System32", "$env:SystemRoot\LiveKernelReports", $env:ProgramFiles) { if (Test-Path $x) { Refuses "refuses $x" $x 'not an item' } }
    Run -Mode Remove -Path "$box\*" -Execute; Check 'refuses wildcards' ($code -eq 2)

    # Node.js versions
    $env:NVM_HOME = "$box\nvm"; $env:NVM_SYMLINK = "$box\active"
    foreach ($n in 'v0.1.1', 'v0.2.2', 'v0.3.3') { New-Item -ItemType Directory "$box\nvm\$n" -Force | Out-Null; 'x' | Set-Content "$box\nvm\$n\node.exe" }
    cmd /c mklink /J "$box\active" "$box\nvm\v0.1.1" | Out-Null; 'v0.2' | Set-Content "$good\.nvmrc"
    Refuses 'refuses the Node.js version in use' "$box\nvm\v0.1.1" 'in use'
    Refuses 'refuses a Node.js version a project asks for' "$box\nvm\v0.2.2" 'asks for'
    Run -Mode Remove -Path "$box\nvm\v0.3.3"; Check 'judges an unused Node.js version' (($code -eq 0 -and $out -match 'PREVIEW') -or $out -match "asks for '|in time")

    # Playwright browsers
    $env:PLAYWRIGHT_BROWSERS_PATH = "$box\pw"
    foreach ($n in 1, 2, 3) { New-Item -ItemType Directory "$box\pw\chromium_headless_shell-$n" -Force | Out-Null }
    New-Item -ItemType Directory "$box\tool\playwright-core" -Force | Out-Null; '{"browsers":[{"name":"chromium-headless-shell","revision":"2"}]}' | Set-Content "$box\tool\playwright-core\browsers.json"
    Refuses 'refuses the newest browser' "$box\pw\chromium_headless_shell-3" 'newest'
    Refuses 'refuses a browser a tool needs' "$box\pw\chromium_headless_shell-2" 'needs it'
    Run -Mode Remove -Path "$box\pw\chromium_headless_shell-1" -Execute; Check 'removes an unused browser' (($code -eq 0 -and -not (Test-Path "$box\pw\chromium_headless_shell-1")) -or $out -match 'in time')

    # Visual Studio setup files
    foreach ($n in 'Microsoft.VisualStudio.A', 'Microsoft.VisualCpp.B', 'Microsoft.Build.C') { New-Item -ItemType Directory "$temp\$n" -Force | Out-Null; 'x' | Set-Content "$temp\$n\p.vsix" }
    'x' | Set-Content "$temp\notes.docx"; Refuses 'refuses setup files mixed with other files' $temp 'other files|is running'
    Remove-Item "$temp\notes.docx"; Run -Mode Remove -Path $temp -Execute; Check 'removes Visual Studio setup files' (($code -eq 0 -and -not (Test-Path $temp)) -or $out -match 'is running')

    Run -Mode List; Check 'list explains each item' ($code -eq 0 -and $out -match 'Nothing was deleted' -and $out -match 'KEEP.*nolock.*lock file' -and (Test-Path "$box\nolock\node_modules"))
} finally {
    $env:NVM_HOME = $oldNvm; $env:NVM_SYMLINK = $oldLink; $env:PLAYWRIGHT_BROWSERS_PATH = $oldPw
    if ($held) { $held.Close() }
    foreach ($l in "$box\active", "$box\j", "$good\node_modules\link") { if (Test-Path -LiteralPath $l) { [IO.Directory]::Delete($l, $false) } }
    Remove-Item -LiteralPath $box, $temp -Recurse -Force -ErrorAction SilentlyContinue
}
"$bad failed"; exit [int]($bad -gt 0)
