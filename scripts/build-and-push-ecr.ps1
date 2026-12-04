param(
  [string]$AwsRegion = "us-east-2",
  [string]$Tag = "v1.0.0"
)
$ErrorActionPreference = "Stop"

Push-Location "$PSScriptRoot\..\infra"
$ecrFrontend = terraform output -raw ecr_frontend_repository_url
$ecrApi = terraform output -raw ecr_api_repository_url
Pop-Location

$registry = ($ecrApi -split "/")[0]
Write-Host "Autenticando Docker en Amazon ECR ($registry)..." -ForegroundColor Cyan
aws ecr get-login-password --region $AwsRegion | docker login --username AWS --password-stdin $registry

Write-Host "Construyendo y publicando frontend:$Tag ..." -ForegroundColor Cyan
docker build -t "${ecrFrontend}:${Tag}" "$PSScriptRoot\..\apps\frontend"
docker push "${ecrFrontend}:${Tag}"

Write-Host "Construyendo y publicando api:$Tag ..." -ForegroundColor Cyan
docker build -t "${ecrApi}:${Tag}" "$PSScriptRoot\..\apps\api"
docker push "${ecrApi}:${Tag}"

Write-Host "Imágenes publicadas correctamente con etiqueta $Tag." -ForegroundColor Green
