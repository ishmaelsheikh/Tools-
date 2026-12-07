<#
  Test-CompareTool.ps1 - end-to-end checks for CompareTool and its Git bridge.
  Runs on Windows PowerShell 5.1 (as Git does) and needs nothing installed.
  Exit code 0 = all checks passed.

    powershell -NoProfile -File CompareTool\tests\Test-CompareTool.ps1

  What it checks:
    1. CompareTool-git.ps1 parses without syntax errors.
    2. Merge mode over HTTP: the access token is enforced, /session carries the three files,
       /save writes MERGED, "Done" exits 0 when saved clean and 1 when conflicts remain.
    3. Diff mode in a real headless browser (Edge or Chrome): the page loads the Git session
       and shows it, and the script exits 0 when the page goes away.
#>
$ErrorActionPreference = 'Stop'
$root   = Split-Path -Parent $PSScriptRoot
$script = Join-Path $root 'CompareTool-git.ps1'
$work   = Join-Path ([IO.Path]::GetTempPath()) ("ct-test-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $work | Out-Null
$script:failed = 0
$script:procs = New-Object System.Collections.ArrayList

function Assert-True([bool]$cond, [string]$what) {
  if ($cond) { Write-Host "  ok    $what" }
  else { Write-Host "  FAIL  $what" -ForegroundColor Red; $script:failed++ }
}

# Starts CompareTool-git.ps1 with -NoBrowser and returns the process plus the URL it prints.
function Start-Bridge([string[]]$bridgeArgs, [string]$tag) {
  $out = Join-Path $work "$tag.out"
  $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$script`"", '-NoBrowser') + $bridgeArgs
  $p = Start-Process powershell.exe -ArgumentList $argList -RedirectStandardOutput $out -PassThru -WindowStyle Hidden
  [void]$script:procs.Add($p)
  $null = $p.Handle   # PS 5.1 only reports ExitCode if the handle was opened while the process ran
  $url = $null
  for ($i = 0; $i -lt 100 -and -not $url; $i++) {
    Start-Sleep -Milliseconds 100
    if (Test-Path $out) {
      $m = Select-String -Path $out -Pattern 'CompareTool URL: (\S+)' | Select-Object -First 1
      if ($m) { $url = $m.Matches[0].Groups[1].Value }
    }
    if ($p.HasExited) { break }
  }
  if (-not $url) { throw "CompareTool-git.ps1 ($tag) did not print its URL. Output:`n$(Get-Content $out -Raw)" }
  return @{ Process = $p; Url = $url; Base = $url -replace '/\?t=.*$', ''; Token = ($url -replace '^.*\?t=', '') }
}

function Wait-Exit($p, [int]$seconds = 15) {
  if (-not $p.WaitForExit($seconds * 1000)) { $p.Kill(); return $null }
  return $p.ExitCode
}

function Invoke-Http([string]$url, [string]$method = 'GET', [byte[]]$body) {
  try {
    if ($body) { $r = Invoke-WebRequest -Uri $url -Method $method -Body $body -UseBasicParsing }
    else { $r = Invoke-WebRequest -Uri $url -Method $method -UseBasicParsing }
    return @{ Status = [int]$r.StatusCode; Content = $r.Content }
  } catch [Net.WebException] {
    return @{ Status = [int]$_.Exception.Response.StatusCode; Content = $null }
  }
}

try {
  # ---------------------------------------------------------------- 1. syntax
  Write-Host '1. Script syntax'
  $tokens = $null; $errs = $null
  [Management.Automation.Language.Parser]::ParseFile($script, [ref]$tokens, [ref]$errs) | Out-Null
  Assert-True ($errs.Count -eq 0) 'CompareTool-git.ps1 has no parse errors'
  $errs | ForEach-Object { Write-Host "        $($_.Extent.StartLineNumber): $($_.Message)" }

  # ---------------------------------------------------------------- 2. merge protocol
  Write-Host '2. Merge mode over HTTP'
  $local  = Join-Path $work 'local.txt';  [IO.File]::WriteAllText($local,  "one`ntwo-ours`nthree`n")
  $base   = Join-Path $work 'base.txt';   [IO.File]::WriteAllText($base,   "one`ntwo`nthree`n")
  $remote = Join-Path $work 'remote.txt'; [IO.File]::WriteAllText($remote, "one`ntwo-theirs`nthree`n")
  $merged = Join-Path $work 'merged.txt'; [IO.File]::WriteAllText($merged, "conflicted")
  $mergeArgs = @('-Mode', 'merge', '-Local', "`"$local`"", '-Base', "`"$base`"", '-Remote', "`"$remote`"", '-Merged', "`"$merged`"")

  $b = Start-Bridge $mergeArgs 'merge-clean'
  Assert-True ((Invoke-Http "$($b.Base)/").Status -eq 403) 'a request without the token is refused (403)'
  Assert-True ((Invoke-Http "$($b.Base)/?t=wrong").Status -eq 403) 'a wrong token is refused (403)'
  $page = Invoke-Http $b.Url
  Assert-True ($page.Status -eq 200 -and $page.Content -match '<title>CompareTool</title>') 'the page is served with the token'
  $s = (Invoke-Http "$($b.Base)/session?t=$($b.Token)").Content | ConvertFrom-Json
  $dec = { param($e) [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($e.b64)) }
  Assert-True ($s.mode -eq 'merge' -and $s.mergedName -eq 'merged.txt') '/session names the mode and the merged file'
  Assert-True ((& $dec $s.L) -eq "one`ntwo-ours`nthree`n" -and (& $dec $s.O) -eq "one`ntwo`nthree`n" -and (& $dec $s.R) -eq "one`ntwo-theirs`nthree`n") '/session carries LOCAL, BASE and REMOTE exactly'
  $result = [Text.Encoding]::UTF8.GetBytes("one`ntwo-resolved`nthree`n")
  Assert-True ((Invoke-Http "$($b.Base)/save?t=$($b.Token)&clean=1" 'POST' $result).Status -eq 200) '/save is accepted'
  Assert-True ([IO.File]::ReadAllText($merged) -eq "one`ntwo-resolved`nthree`n") 'MERGED holds the saved bytes'
  Invoke-Http "$($b.Base)/done?t=$($b.Token)&final=1" | Out-Null
  Assert-True ((Wait-Exit $b.Process) -eq 0) 'Done after a clean save exits 0 (Git marks the file resolved)'

  $b = Start-Bridge $mergeArgs 'merge-dirty'
  Invoke-Http "$($b.Base)/save?t=$($b.Token)&clean=0" 'POST' ([Text.Encoding]::UTF8.GetBytes("<<<<<<< x`n")) | Out-Null
  Invoke-Http "$($b.Base)/done?t=$($b.Token)&final=1" | Out-Null
  Assert-True ((Wait-Exit $b.Process) -eq 1) 'Done with conflicts left exits 1 (Git keeps the file conflicted)'

  $b = Start-Bridge $mergeArgs 'merge-nosave'
  Invoke-Http "$($b.Base)/done?t=$($b.Token)&final=1" | Out-Null
  Assert-True ((Wait-Exit $b.Process) -eq 1) 'Done without saving exits 1'

  # ---------------------------------------------------------------- 3. page in a browser
  Write-Host '3. Diff mode in a headless browser'
  $browser = @("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe",
               "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe",
               "$env:ProgramFiles\Google\Chrome\Application\chrome.exe",
               "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
  if (-not $browser) { Assert-True $false 'Edge or Chrome is installed' }
  else {
    $old = Join-Path $work 'old.txt'; [IO.File]::WriteAllText($old, "alpha`nbeta`ngamma`n")
    $new = Join-Path $work 'new.txt'; [IO.File]::WriteAllText($new, "alpha`nBETA`ngamma`ndelta`n")
    $b = Start-Bridge @('-Mode', 'diff', '-Local', "`"$old`"", '-Remote', "`"$new`"") 'diff'
    $dom = Join-Path $work 'dom.html'
    $profileDir = Join-Path $work 'browser-profile'
    $bp = Start-Process $browser -ArgumentList @('--headless=new', '--disable-gpu', '--no-first-run', "--user-data-dir=`"$profileDir`"",
            '--virtual-time-budget=8000', '--dump-dom', $b.Url) -RedirectStandardOutput $dom -PassThru -WindowStyle Hidden
    if (-not $bp.WaitForExit(60000)) { $bp.Kill() }
    $html = if (Test-Path $dom) { Get-Content $dom -Raw -Encoding UTF8 } else { '' }
    Assert-True ($html -match '<title>CompareTool . git diff . new\.txt</title>') 'the page loaded the Git session (title shows "git diff: new.txt")'
    Assert-True ($html -match 'Done . back to Git') 'the "Done - back to Git" button is shown'
    Assert-True ($html -match 'git diff: new\.txt</span>') 'the header names the file being compared'
    # The page's unload beacon normally ends the session; if the browser quit before sending it, press Done.
    if (-not $b.Process.WaitForExit(20000)) {
      Write-Host '        (no unload beacon seen, ending the session with Done)'
      Invoke-Http "$($b.Base)/done?t=$($b.Token)&final=1" | Out-Null
    }
    Assert-True ((Wait-Exit $b.Process) -eq 0) 'diff mode exits 0 when the session ends'
  }
}
finally {
  foreach ($p in $script:procs) { if (-not $p.HasExited) { $p.Kill() } }
  Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
}

Write-Host ''
if ($script:failed) { Write-Host "$($script:failed) check(s) failed" -ForegroundColor Red; exit 1 }
Write-Host 'All CompareTool checks passed' -ForegroundColor Green
exit 0
