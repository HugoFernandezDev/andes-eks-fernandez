param(
  [string]$AwsRegion = "us-east-2"
)
$ErrorActionPreference = "Stop"

Push-Location "$PSScriptRoot\..\infra"
$clusterName = terraform output -raw cluster_name
$vpcId = terraform output -raw vpc_id
$albRoleArn = terraform output -raw alb_controller_role_arn
Pop-Location

Write-Host "1. Actualizando kubeconfig para $clusterName..." -ForegroundColor Cyan
aws eks update-kubeconfig --region $AwsRegion --name $clusterName

Write-Host "2. Instalando metrics-server con Helm..." -ForegroundColor Cyan
helm repo add metrics-server https://kubernetes-sigs.github.io/metrics-server/
helm repo add eks https://aws.github.io/eks-charts
helm repo update

helm upgrade --install metrics-server metrics-server/metrics-server `
  --namespace kube-system

Write-Host "3. Instalando AWS Load Balancer Controller con Helm (IRSA)..." -ForegroundColor Cyan
helm upgrade --install aws-load-balancer-controller eks/aws-load-balancer-controller `
  --namespace kube-system `
  --set clusterName=$clusterName `
  --set region=$AwsRegion `
  --set vpcId=$vpcId `
  --set serviceAccount.create=true `
  --set serviceAccount.name=aws-load-balancer-controller `
  --set "serviceAccount.annotations.eks\.amazonaws\.com/role-arn=$albRoleArn"

Write-Host "4. Creando StorageClass gp3 (EBS CSI Driver)..." -ForegroundColor Cyan
kubectl apply -f "$PSScriptRoot\..\k8s\01-storageclass-gp3.yaml"

Write-Host "5. Verificando pods en kube-system y métricas de nodos..." -ForegroundColor Green
kubectl rollout status deployment/metrics-server -n kube-system --timeout=120s
kubectl rollout status deployment/aws-load-balancer-controller -n kube-system --timeout=120s
kubectl get pods -n kube-system
kubectl top nodes
