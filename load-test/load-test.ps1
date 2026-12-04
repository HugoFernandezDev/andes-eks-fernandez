param(
  [Parameter(Mandatory = $true)]
  [string]$BaseUrl,
  [int]$DurationSeconds = 200,
  [int]$Concurrency = 16
)

Write-Host "Iniciando prueba de carga contra $BaseUrl/api/products?work=1 durante $DurationSeconds s ($Concurrency workers)..." -ForegroundColor Cyan
$endTime = (Get-Date).AddSeconds($DurationSeconds)
$jobs = @()

for ($i = 1; $i -le $Concurrency; $i++) {
  $jobs += Start-Job -ScriptBlock {
    param($url, $until)
    $ok = 0
    $fail = 0
    while ((Get-Date) -lt $until) {
      try {
        $resp = Invoke-WebRequest -Uri "$url/api/products?work=1" -UseBasicParsing -TimeoutSec 10
        if ($resp.StatusCode -eq 200) { $ok++ } else { $fail++ }
      } catch {
        $fail++
      }
    }
    [PSCustomObject]@{ Ok = $ok; Fail = $fail }
  } -ArgumentList $BaseUrl.TrimEnd('/'), $endTime
}

Write-Host "Monitorea el escalado en otra terminal con: kubectl get hpa -n andes-prod -w" -ForegroundColor Yellow
$results = $jobs | Wait-Job | Receive-Job
$jobs | Remove-Job

$totalOk = ($results | Measure-Object -Property Ok -Sum).Sum
$totalFail = ($results | Measure-Object -Property Fail -Sum).Sum
$total = $totalOk + $totalFail
Write-Host "=== Resumen de Prueba de Carga ===" -ForegroundColor Green
Write-Host "Total requests : $total"
Write-Host "Exitosos (200) : $totalOk"
Write-Host "Fallidos       : $totalFail"
Write-Host "Tasa de éxito  : $(if ($total -gt 0) { [math]::Round(($totalOk / $total) * 100, 2) } else { 0 })%"
