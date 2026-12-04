param(
  [Parameter(Mandatory = $true)]
  [string]$AlbUrl,
  [string]$AwsRegion = "us-east-2"
)
$ErrorActionPreference = "Stop"

Push-Location "$PSScriptRoot\..\infra"
$ecrApi = terraform output -raw ecr_api_repository_url
Pop-Location

$cleanUrl = $AlbUrl.TrimEnd('/')

Write-Host "=== FASE 8.1: Publicando v1.1.0 y verificando actualización sin cortes ===" -ForegroundColor Cyan
$registry = ($ecrApi -split "/")[0]
aws ecr get-login-password --region $AwsRegion | docker login --username AWS --password-stdin $registry
docker build -t "${ecrApi}:v1.1.0" "$PSScriptRoot\..\apps\api"
docker push "${ecrApi}:v1.1.0"

# Bucle de verificación continua en segundo plano durante el rollout
$curlJob = Start-Job -ScriptBlock {
  param($url)
  $errors = 0
  $results = @()
  for ($i = 1; $i -le 45; $i++) {
    try {
      $resp = Invoke-RestMethod -Uri "$url/api/health" -TimeoutSec 5
      $results += "[$(Get-Date -Format 'HH:mm:ss')] HTTP 200 | version=$($resp.version) | pod=$($resp.pod)"
    } catch {
      $errors++
      $results += "[$(Get-Date -Format 'HH:mm:ss')] ERROR: $($_.Exception.Message)"
    }
    Start-Sleep -Seconds 1
  }
  [PSCustomObject]@{ Errors = $errors; Lines = $results }
} -ArgumentList $cleanUrl

kubectl -n andes-prod set env deployment/api APP_VERSION=v1.1.0
kubectl -n andes-prod set image deployment/api api="${ecrApi}:v1.1.0"
kubectl -n andes-prod annotate deployment/api kubernetes.io/change-cause="Release v1.1.0 sin cortes" --overwrite
kubectl -n andes-prod rollout status deployment/api --timeout=240s

$curlSummary = $curlJob | Wait-Job | Receive-Job
$curlJob | Remove-Job
$curlSummary.Lines | ForEach-Object { Write-Host $_ }
Write-Host "Total de cortes durante el despliegue v1.1.0: $($curlSummary.Errors)" -ForegroundColor Green

Write-Host "`n=== FASE 8.2: Desplegando v1.2.0 rota (imagen inexistente) y diagnosticando ===" -ForegroundColor Yellow
kubectl -n andes-prod set image deployment/api api="${ecrApi}:v1.2.0-broken"
kubectl -n andes-prod annotate deployment/api kubernetes.io/change-cause="Release v1.2.0 rota (prueba de rollback)" --overwrite
Start-Sleep -Seconds 15
kubectl -n andes-prod get pods -l app=api
$badPod = kubectl -n andes-prod get pods -l app=api --sort-by=.metadata.creationTimestamp -o jsonpath="{.items[-1].metadata.name}"
kubectl -n andes-prod describe pod $badPod | Select-String -Pattern "Events:|Failed|ErrImagePull|ImagePullBackOff" -Context 0,3

Write-Host "`n=== FASE 8.3: Ejecutando Rollback con kubectl rollout undo ===" -ForegroundColor Green
kubectl -n andes-prod rollout undo deployment/api
kubectl -n andes-prod rollout status deployment/api --timeout=180s
kubectl -n andes-prod rollout history deployment/api
kubectl -n andes-prod get pods -l app=api -o wide
