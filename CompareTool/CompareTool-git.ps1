<#
  CompareTool-git.ps1 - lets Git use CompareTool as its mergetool / difftool.
  Uses only what ships with Windows (PowerShell 5.1, .NET HttpListener, Edge). Nothing is installed.

  Git starts this script and waits. The script:
    1. reads the files Git passes (LOCAL, BASE, REMOTE),
    2. serves CompareTool.html on http://localhost:<random port> with a random access token,
    3. opens it in an Edge app window,
    4. writes the result to MERGED when you press Save,
    5. exits when the window is closed: 0 = resolved (saved without conflict markers), 1 = not resolved.

  Git setup (done once):
    git config --global mergetool.comparetool.cmd "powershell.exe -NoProfile -File 'C:/Programme/Tools/CompareTool/CompareTool-git.ps1' -Mode merge -Local \"$LOCAL\" -Base \"$BASE\" -Remote \"$REMOTE\" -Merged \"$MERGED\""
    git config --global mergetool.comparetool.trustExitCode true
    git config --global merge.tool comparetool
#>
param(
  [ValidateSet('merge', 'diff')][string]$Mode = 'merge',
  [string]$Local,
  [string]$Base,
  [string]$Remote,
  [string]$Merged,
  [switch]$NoBrowser   # only print the URL (for testing or another browser)
)
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$htmlBytes = [IO.File]::ReadAllBytes((Join-Path $here 'CompareTool.html'))

function Get-FullPath([string]$p) {
  if (-not $p) { return $null }
  return $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($p)
}
function New-Entry([string]$path, [string]$label) {
  $full = Get-FullPath $path
  $exists = [bool]($full -and (Test-Path -LiteralPath $full -PathType Leaf))
  $b64 = ''
  if ($exists) { $b64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes($full)) }
  return [ordered]@{ label = $label; present = $exists; b64 = $b64 }
}

$mergedFull = Get-FullPath $Merged
if ($Mode -eq 'merge') {
  if (-not $mergedFull) { Write-Error 'MERGED path is required in merge mode.'; exit 1 }
  $session = [ordered]@{
    mode = 'merge'
    mergedName = Split-Path -Leaf $mergedFull
    L = New-Entry $Local 'LOCAL (ours)'
    O = New-Entry $Base 'BASE'
    R = New-Entry $Remote 'REMOTE (theirs)'
  }
} else {
  $name = if ($mergedFull) { Split-Path -Leaf $mergedFull } elseif ($Remote) { Split-Path -Leaf $Remote } else { 'file' }
  $session = [ordered]@{
    mode = 'diff'
    mergedName = $name
    L = New-Entry $Local "$name (old)"
    R = New-Entry $Remote "$name (new)"
  }
}
$sessionBytes = [Text.Encoding]::UTF8.GetBytes(($session | ConvertTo-Json -Compress -Depth 4))

# ---- start a localhost-only listener on a free random port ----
$token = [guid]::NewGuid().ToString('N')
$listener = $null
for ($i = 0; $i -lt 25 -and -not $listener; $i++) {
  $port = Get-Random -Minimum 49300 -Maximum 65000
  $l = New-Object Net.HttpListener
  $l.Prefixes.Add("http://localhost:$port/")
  try { $l.Start(); $listener = $l } catch { $l.Close() }
}
if (-not $listener) { Write-Error 'Could not open a local port for CompareTool.'; exit 1 }
$url = "http://localhost:$port/?t=$token"

# ---- open the page in its own Edge window (default browser as fallback) ----
$edge = @("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe",
          "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
if ($NoBrowser) { Write-Host "CompareTool URL: $url" }
elseif ($edge) { Start-Process -FilePath $edge -ArgumentList "--app=$url", '--window-size=1400,900' }
else { Start-Process $url }
Write-Host "CompareTool: $Mode '$($session.mergedName)' is open in a window. Close the window when you are done."

# ---- serve requests until the window is closed ----
$saved = $false; $clean = $false; $loaded = $false
$lastSeen = Get-Date; $doneAt = $null
$task = $listener.GetContextAsync()
try {
  while ($true) {
    if (-not $task.Wait(500)) {
      $now = Get-Date
      # 'done' arrives when the page unloads; wait briefly in case it was only a reload
      if ($doneAt -and ($now - $doneAt).TotalSeconds -gt 3) { break }
      $idle = ($now - $lastSeen).TotalSeconds
      # the page pings every 10 s (about once a minute when minimized), so 150 s of silence means it is gone
      if ((-not $loaded -and $idle -gt 120) -or ($loaded -and $idle -gt 150)) {
        Write-Host 'CompareTool: the window stopped responding, giving up.'; break
      }
      continue
    }
    $ctx = $task.Result
    $task = $listener.GetContextAsync()
    $req = $ctx.Request; $res = $ctx.Response
    $lastSeen = Get-Date
    $status = 200; $body = $null; $type = 'text/plain; charset=utf-8'; $finish = $false
    $path = $req.Url.AbsolutePath
    if ($req.QueryString['t'] -ne $token) { $status = 403 }
    elseif ($path -eq '/' -and $req.HttpMethod -eq 'GET') { $body = $htmlBytes; $type = 'text/html; charset=utf-8'; $loaded = $true; $doneAt = $null }
    elseif ($path -eq '/session') { $body = $sessionBytes; $type = 'application/json; charset=utf-8' }
    elseif ($path -eq '/ping') { $doneAt = $null }
    elseif ($path -eq '/save' -and $req.HttpMethod -eq 'POST' -and $Mode -eq 'merge') {
      $ms = New-Object IO.MemoryStream
      $req.InputStream.CopyTo($ms)
      [IO.File]::WriteAllBytes($mergedFull, $ms.ToArray())
      $saved = $true; $clean = ($req.QueryString['clean'] -eq '1')
      Write-Host ("CompareTool: saved {0}{1}" -f $session.mergedName, $(if ($clean) { '' } else { ' (still has conflict markers)' }))
    }
    elseif ($path -eq '/done') {
      if ($req.QueryString['final'] -eq '1') { $finish = $true }   # the "Done" button
      else { $doneAt = Get-Date }                                    # window closing (or reloading)
    }
    else { $status = 404 }
    $res.StatusCode = $status
    $res.Headers.Add('Cache-Control', 'no-store')
    if ($body) { $res.ContentType = $type; $res.ContentLength64 = $body.Length; $res.OutputStream.Write($body, 0, $body.Length) }
    $res.Close()
    if ($finish) { break }
  }
} finally {
  $listener.Stop(); $listener.Close()
}

if ($Mode -eq 'diff') { exit 0 }
if ($saved -and $clean) { Write-Host 'CompareTool: merge resolved.'; exit 0 }
if ($saved) { Write-Host 'CompareTool: saved with unresolved conflicts - Git will keep the file marked as conflicted.' }
else { Write-Host 'CompareTool: window closed without saving - merge not resolved.' }
exit 1
