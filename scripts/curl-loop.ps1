<#
.SYNOPSIS
  Evidence tool for Tasks 4 (self-healing) and 7 (zero downtime).
  Repeatedly curls the ALB endpoint, logs timestamp + HTTP code + API
  version, and prints a success/failure summary. Exit code 0 only when
  there were zero failed requests.
.EXAMPLE
  powershell -File scripts\curl-loop.ps1 -Url http://<alb>/api/version -OutFile evidence\task7-zero-downtime.log -MaxSeconds 600
#>
param(
  [Parameter(Mandatory = $true)][string]$Url,
  [Parameter(Mandatory = $true)][string]$OutFile,
  [int]$IntervalSec = 1,
  [int]$MaxSeconds = 600
)

$start = Get-Date
$deadline = $start.AddSeconds($MaxSeconds)
$total = 0; $failed = 0; $versions = @{}
"TASK curl-loop start=$($start.ToString('o')) url=$Url interval=${IntervalSec}s max=${MaxSeconds}s" | Tee-Object -FilePath $OutFile

while ((Get-Date) -lt $deadline) {
  $total++
  $ts = (Get-Date).ToString('HH:mm:ss')
  # -w appends the HTTP code on its own line; body comes first.
  $raw = & curl.exe -s -m 10 -w "`n%{http_code}" $Url 2>$null
  $lines = $raw -split "`n"
  $code = $lines[-1].Trim()
  $body = $null
  try { $body = (($lines[0..($lines.Count - 2)] -join '') | ConvertFrom-Json) } catch { $body = $null }
  $ver = if ($body -and $body.version) { $body.version } else { '-' }
  $iid = if ($body -and $body.instance_id) { $body.instance_id } else { '-' }
  if ($code -eq '200') {
    if ($versions.ContainsKey($ver)) { $versions[$ver]++ } else { $versions[$ver] = 1 }
    "$ts #$total HTTP $code version=$ver instance=$iid" | Tee-Object -Append -FilePath $OutFile
  } else {
    $failed++
    "$ts #$total FAILED HTTP $code version=$ver instance=$iid" | Tee-Object -Append -FilePath $OutFile
  }
  Start-Sleep -Seconds $IntervalSec
}

$end = Get-Date
$verStr = (@($versions.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ',')
$summary = "SUMMARY total=$total failed=$failed succeeded=$($total - $failed) versions=$verStr start=$($start.ToString('o')) end=$($end.ToString('o'))"
$summary | Tee-Object -Append -FilePath $OutFile
if ($failed -gt 0) { exit 2 } else { exit 0 }
