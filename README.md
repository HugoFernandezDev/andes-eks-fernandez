# Andes Market — Despliegue de Infraestructura Kubernetes en Amazon EKS (`S09 · AP7`)

Plataforma de comercio electrónico de 3 capas (**Frontend Nginx**, **API REST Node.js** y **PostgreSQL StatefulSet + EBS gp3**) aprovisionada 100 % como código con **Terraform** en **Amazon EKS** (`us-east-2`), expuesta mediante **AWS Load Balancer Controller (ALB)**, con escalado automático **HPA**, actualizaciones sin cortes (**RollingUpdate**), observabilidad en **CloudWatch** y despliegue continuo con **GitHub Actions + OIDC**.

- **Estudiante:** Hugo Adrián Fernández Audante
- **Curso:** Kubernetes y DevOps — S09 · AP7
- **Clúster EKS:** `andes-eks-fernandez` (`us-east-2`, Kubernetes `1.35`)
- **Etiquetas obligatorias:** `Proyecto=AP7`, `Alumno=fernandez-hugo`
- **Video de sustentación (5–8 min):** [Ver video en Google Drive](https://drive.google.com/file/d/1HdvQr1AvJup1NXKy8tWsV1uHwu-ANNIB/view?usp=sharing)

---

## Estructura del repositorio

```text
andes-eks-fernandez/
├── infra/                    # Terraform IaC: VPC 10.0.0.0/16, EKS, 2x c7i-flex.large, IRSA, OIDC, ECR, AWS Budget
├── apps/
│   ├── frontend/             # UI Andes Market + Nginx unprivileged (multi-stage, UID 101 no root)
│   └── api/                  # API REST Node.js/Express + pg (multi-stage, UID 1001 no root)
├── k8s/                      # Manifiestos Kubernetes (namespace andes-prod, StatefulSet, ConfigMap, HPA, Ingress ALB)
│   └── local/                # Ingress NGINX para pruebas gratuitas en Minikube
├── .github/workflows/        # Pipeline CI/CD GitHub Actions con OIDC hacia AWS (sin llaves fijas)
├── load-test/                # Scripts de prueba de carga (k6 + PowerShell)
├── scripts/                  # Scripts PowerShell reproducibles para Fases 3 a 9
└── docs/                     # Diagrama de arquitectura e informe PDF final
```

---

## Prerrequisitos

- AWS CLI v2 autenticado en cuenta nueva AWS Free Plan (`aws sts get-caller-identity`)
- Terraform `>= 1.6`
- `kubectl` (compatible con Kubernetes 1.32)
- Helm 3
- Docker Desktop
- `k6` (o el script incluido `load-test/load-test.ps1`)

---

## 0. Práctica local gratuita con Minikube (Costo: $0)

Antes de crear recursos en AWS, valida la aplicación y manifiestos localmente:

```powershell
minikube start --cpus=2 --memory=3072
minikube addons enable metrics-server
minikube addons enable ingress

# Construir imágenes dentro del daemon de Minikube
& minikube -p minikube docker-env --shell powershell | Invoke-Expression
docker build -t andes-market/frontend:v1.0.0 ./apps/frontend
docker build -t andes-market/api:v1.0.0 ./apps/api

# Desplegar en andes-prod
kubectl apply -f k8s/00-namespace.yaml
kubectl create secret generic db-secret -n andes-prod `
  --from-literal=POSTGRES_USER=andes_admin `
  --from-literal=POSTGRES_PASSWORD="AndesLocal2026!" `
  --from-literal=POSTGRES_DB=andes_market

(Get-Content k8s/03-db-statefulset.yaml -Raw).Replace('storageClassName: gp3', 'storageClassName: standard') | kubectl apply -f -
kubectl apply -f k8s/04-api-configmap.yaml
(Get-Content k8s/05-api-deployment.yaml -Raw).Replace('${ECR_API_URI}', 'andes-market/api') | kubectl apply -f -
(Get-Content k8s/06-frontend-deployment.yaml -Raw).Replace('${ECR_FRONTEND_URI}', 'andes-market/frontend') | kubectl apply -f -
kubectl apply -f k8s/local/ingress-local.yaml
kubectl apply -f k8s/08-hpa-api.yaml

kubectl get all,ingress,hpa,pvc -n andes-prod
```

---

## 1. Crear toda la infraestructura en AWS (Fases 1 a 6)

> **Seguridad:** Nunca subas `terraform.tfvars`, `*.tfstate` ni Secrets reales al repositorio (todos están bloqueados en `.gitignore`).

```powershell
# Fase 1 y 2: VPC (10.0.0.0/16, 1 NAT GW) + EKS (2 nodos c7i-flex.large en subredes privadas) + ECR + OIDC + Budget $10
Copy-Item infra/terraform.tfvars.example infra/terraform.tfvars
# Edita infra/terraform.tfvars con tu correo para alertas de AWS Budgets

Set-Location infra
terraform init
terraform plan -out=ap7.tfplan
terraform apply ap7.tfplan
Set-Location ..

# Fase 3: Complementos (metrics-server, AWS Load Balancer Controller con IRSA, StorageClass gp3)
.\scripts\setup-addons.ps1

# Fase 4: Construir y subir imágenes v1.0.0 a Amazon ECR
.\scripts\build-and-push-ecr.ps1 -Tag v1.0.0

# Fase 5 y 6: Desplegar aplicación 3 capas + Ingress ALB + HPA
.\scripts\deploy-app.ps1 -DbPassword "TuPasswordSeguro2026!" -Tag v1.0.0

# Obtener URL pública del ALB
kubectl get ingress andes-market-ingress -n andes-prod
```

---

## 2. Probar HPA, actualización sin cortes y rollback (Fases 7 y 8)

```powershell
# Reemplaza con el DNS real de tu ALB
$ALB_URL = "http://$(kubectl get ingress andes-market-ingress -n andes-prod -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')"

# Fase 7: Prueba de carga de 3m30s (abre otra terminal con: kubectl get hpa -n andes-prod -w)
k6 run -e BASE_URL=$ALB_URL load-test/load-test.js
# Alternativa sin k6:
# .\load-test\load-test.ps1 -BaseUrl $ALB_URL -DurationSeconds 200

# Fase 8: RollingUpdate v1.1.0 sin cortes + fallo intencional v1.2.0 + diagnóstico + rollback
.\scripts\test-rolling-and-rollback.ps1 -AlbUrl $ALB_URL
```

---

## 3. Configurar CI/CD con GitHub Actions + OIDC (Fase 9)

1. Obtén el ARN del rol OIDC creado por Terraform:
   ```powershell
   terraform -chdir=infra output -raw github_actions_role_arn
   ```
2. En tu repositorio de GitHub ve a **Settings → Secrets and variables → Actions → New repository secret**:
   - Nombre: `AWS_ROLE_ARN`
   - Valor: el ARN obtenido en el paso 1.
3. Haz un cambio en `apps/api/server.js` y ejecuta `git push origin main`: el workflow `.github/workflows/deploy-api.yml` construirá la imagen, la subirá a ECR y ejecutará un RollingUpdate automático en `andes-prod` sin llaves estáticas de AWS.

---

## 4. Destruir toda la infraestructura al terminar (Obligatorio)

Para evitar consumir créditos innecesarios (y evitar penalización de −2 pts por clúster activo > 24 h):

```powershell
.\scripts\destroy-all.ps1
```

Este script elimina primero el `Ingress` (para que el AWS Load Balancer Controller borre el ALB limpiamente), borra el namespace `andes-prod` y los PVCs/volúmenes EBS, desinstala los charts de Helm, ejecuta `terraform destroy -auto-approve` y verifica que no queden ALB, NAT Gateways ni volúmenes EBS huérfanos.
