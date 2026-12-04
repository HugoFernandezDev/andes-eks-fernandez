param(
  [string]$AwsRegion = "us-east-2"
)
$ErrorActionPreference = "Continue"

Write-Host "1. Eliminando Ingress (para que AWS Load Balancer Controller borre el ALB antes de terraform destroy)..." -ForegroundColor Yellow
kubectl delete ingress andes-market-ingress -n andes-prod --ignore-not-found
Start-Sleep -Seconds 25

Write-Host "2. Eliminando namespace andes-prod (y PVCs/volúmenes EBS asociados)..." -ForegroundColor Yellow
kubectl delete namespace andes-prod --ignore-not-found --wait=true --timeout=180s

Write-Host "3. Desinstalando AWS Load Balancer Controller y metrics-server..." -ForegroundColor Yellow
helm uninstall aws-load-balancer-controller -n kube-system
helm uninstall metrics-server -n kube-system

Write-Host "4. Ejecutando terraform destroy completo..." -ForegroundColor Red
Push-Location "$PSScriptRoot\..\infra"
terraform destroy -auto-approve
Pop-Location

Write-Host "5. Verificando que NO queden recursos huérfanos en $AwsRegion..." -ForegroundColor Cyan
Write-Host "--- Load Balancers (ALB/NLB) ---"
aws elbv2 describe-load-balancers --region $AwsRegion --query "LoadBalancers[].{Name:LoadBalancerName,State:State.Code}" --output table
Write-Host "--- NAT Gateways activos ---"
aws ec2 describe-nat-gateways --region $AwsRegion --filter "Name=state,Values=available,pending" --query "NatGateways[].{Id:NatGatewayId,State:State}" --output table
Write-Host "--- Volúmenes EBS disponibles (huérfanos) ---"
aws ec2 describe-volumes --region $AwsRegion --filters "Name=status,Values=available" --query "Volumes[].{Id:VolumeId,Size:Size,State:State}" --output table
Write-Host "Limpieza completada." -ForegroundColor Green
