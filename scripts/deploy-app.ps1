param(
  [Parameter(Mandatory = $true)]
  [string]$DbPassword,
  [string]$Tag = "v1.0.0"
)
$ErrorActionPreference = "Stop"

Push-Location "$PSScriptRoot\..\infra"
$ecrFrontend = terraform output -raw ecr_frontend_repository_url
$ecrApi = terraform output -raw ecr_api_repository_url
Pop-Location

$k8sDir = "$PSScriptRoot\..\k8s"

Write-Host "1. Creando namespace andes-prod..." -ForegroundColor Cyan
kubectl apply -f "$k8sDir\00-namespace.yaml"

Write-Host "2. Creando Secret db-secret en el clúster (sin guardarlo en Git)..." -ForegroundColor Cyan
kubectl create secret generic db-secret -n andes-prod `
  --from-literal=POSTGRES_USER=andes_admin `
  --from-literal=POSTGRES_PASSWORD=$DbPassword `
  --from-literal=POSTGRES_DB=andes_market `
  --dry-run=client -o yaml | kubectl apply -f -

Write-Host "3. Desplegando PostgreSQL StatefulSet + ConfigMap..." -ForegroundColor Cyan
kubectl apply -f "$k8sDir\03-db-statefulset.yaml"
kubectl apply -f "$k8sDir\04-api-configmap.yaml"
kubectl rollout status statefulset/db -n andes-prod --timeout=180s

Write-Host "4. Desplegando API y Frontend ($Tag)..." -ForegroundColor Cyan
(Get-Content "$k8sDir\05-api-deployment.yaml" -Raw).Replace('${ECR_API_URI}:v1.0.0', "${ecrApi}:${Tag}") | kubectl apply -f -
(Get-Content "$k8sDir\06-frontend-deployment.yaml" -Raw).Replace('${ECR_FRONTEND_URI}:v1.0.0', "${ecrFrontend}:${Tag}") | kubectl apply -f -

Write-Host "5. Desplegando Ingress (ALB) y HPA..." -ForegroundColor Cyan
kubectl apply -f "$k8sDir\07-ingress-alb.yaml"
kubectl apply -f "$k8sDir\08-hpa-api.yaml"

kubectl rollout status deployment/api -n andes-prod --timeout=180s
kubectl rollout status deployment/frontend -n andes-prod --timeout=180s

Write-Host "=== Estado en namespace andes-prod ===" -ForegroundColor Green
kubectl get all,ingress,hpa,pvc -n andes-prod
