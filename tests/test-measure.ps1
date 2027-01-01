# Uses only its own new folder inside Temp, and removes it afterwards.
$script = Join-Path $PSScriptRoot '..\scripts\measure.ps1'
$box = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) ('Temp\device-cleaner-test-' + [guid]::NewGuid().ToString('N'))
$bad = 0
function Check($name, $ok) { if ($ok) { "ok   $name" } else { "FAIL $name"; $script:bad++ } }
try {
    New-Item -ItemType Directory "$box\in\a\b\c\d\e", "$box\out" | Out-Null
    [IO.File]::WriteAllBytes("$box\in\a\b\c\d\e\deep.bin", (New-Object byte[] (110MB)))
    [IO.File]::WriteAllBytes("$box\out\linked.bin", (New-Object byte[] (200MB)))
    cmd /c mklink /H "$box\in\a\hard.bin" "$box\in\a\b\c\d\e\deep.bin" | Out-Null
    cmd /c mklink /J "$box\in\link" "$box\out" | Out-Null
    $out = (& powershell -NoProfile -ExecutionPolicy Bypass -File $script -Root "$box\in") -join "`n"
    Check 'finishes' ($LASTEXITCODE -eq 0)
    Check 'counts hard links once and skips junctions' ($out -match 'Total: 0[.,]11 GB')
    Check 'lists large files' ($out -match '(deep|hard)\.bin' -and $out -notmatch 'linked\.bin')
} finally {
    if (Test-Path "$box\in\link") { [IO.Directory]::Delete("$box\in\link", $false) }
    Remove-Item -LiteralPath $box -Recurse -Force -ErrorAction SilentlyContinue
}
"$bad failed"; exit [int]($bad -gt 0)
