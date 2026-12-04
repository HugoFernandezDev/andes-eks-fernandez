# S09 · AP7 · Práctica Calificada: Despliegue de Infraestructura K8s en AWS

**Caso:** Migración de Andes Market a Amazon EKS  
**Estudiante:** Hugo Adrián Fernández Audante  
**Código de estudiante:** `[COMPLETAR CÓDIGO]`  
**Curso:** Kubernetes y DevOps  
**Docente:** Jean Simon (`jean.simon@vallegrande.edu.pe`)  
**Repositorio GitHub:** `https://github.com/HugoFernandezDev/andes-eks-fernandez`  
**Enlace al video (5–8 min):** `[PEGAR ENLACE DE YOUTUBE NO LISTADO / GOOGLE DRIVE]`  
**Región AWS:** `us-east-1` · **Clúster:** `andes-eks-fernandez`

---

## 1. Arquitectura de la Solución

La infraestructura de Andes Market está diseñada con aislamiento de red y principios de mínimo privilegio:

- **VPC `10.0.0.0/16`** desplegada en 2 zonas de disponibilidad (`us-east-1a` y `us-east-1b`), con 2 subredes públicas (`10.0.1.0/24`, `10.0.2.0/24`) y 2 privadas (`10.0.11.0/24`, `10.0.12.0/24`).
- Solo el **Application Load Balancer (ALB)** y un **único NAT Gateway** residen en subredes públicas; los **2 nodos worker `c7i-flex.large`** del clúster EKS, los pods de la aplicación y PostgreSQL viven en subredes privadas sin IP pública.
- Todos los recursos llevan las etiquetas obligatorias `Proyecto=AP7` y `Alumno=fernandez-hugo`.
- La autenticación de controladores (ALB Controller, EBS CSI Driver, CloudWatch Observability) y del pipeline CI/CD (GitHub Actions) usa **IRSA / OIDC** sin llaves de acceso fijas.

> `[INSERTAR IMAGEN DEL DIAGRAMA EXPORTADO DESDE docs/architecture-diagram.md]`

---

## 2. Evidencias de las 9 Fases

### Fase 1 · Red base con IaC (Terraform)
- **Archivo:** `infra/vpc.tf` (módulo `terraform-aws-modules/vpc/aws`, 1 NAT Gateway, etiquetas `kubernetes.io/role/elb=1` y `kubernetes.io/role/internal-elb=1`).
- `[PEGAR CAPTURA DE terraform plan Y DE LA VPC / SUBREDES EN CONSOLA AWS]`

### Fase 2 · Clúster Amazon EKS
- **Archivo:** `infra/eks.tf` (clúster `andes-eks-fernandez`, Kubernetes 1.32, node group de 2 nodos `c7i-flex.large`, mínimo 1, máximo 3, OIDC habilitado).
- `[PEGAR SALIDA/CAPTURA DE: kubectl get nodes -o wide EN ESTADO Ready]`

### Fase 3 · Complementos del clúster
- **Script:** `scripts/setup-addons.ps1` (`metrics-server` + `aws-load-balancer-controller` con Helm e IRSA + `aws-ebs-csi-driver` + StorageClass `gp3`).
- `[PEGAR SALIDA/CAPTURA DE: kubectl get pods -n kube-system Y kubectl top nodes]`

### Fase 4 · Imágenes en Amazon ECR
- **Archivos:** `apps/frontend/Dockerfile` (`nginx-unprivileged`, UID 101), `apps/api/Dockerfile` (multi-stage Node 20 Alpine, UID 1001), `infra/ecr.tf` (`scan_on_push = true`), `scripts/build-and-push-ecr.ps1` (etiqueta `v1.0.0`).
- `[PEGAR CAPTURA DE LOS 2 REPOSITORIOS EN AMAZON ECR CON ETIQUETA v1.0.0 Y ESCANEO]`

### Fase 5 · Despliegue de la aplicación (namespace `andes-prod`)
- **Manifiestos:** `k8s/00-namespace.yaml` a `k8s/06-frontend-deployment.yaml` (StatefulSet `db` con PVC 5 Gi `gp3` + Secret creado por CLI, Deployment `api` 2 réplicas + ConfigMap + probes/limits, Deployment `frontend` 2 réplicas).
- `[PEGAR SALIDA DE: kubectl get all -n andes-prod Y OPERACIÓN POST + GET /api/products]`

### Fase 6 · Exposición con Ingress (ALB)
- **Manifiesto:** `k8s/07-ingress-alb.yaml` (`ingressClassName: alb`, `scheme: internet-facing`, `/` → frontend, `/api` → api).
- `[PEGAR CAPTURA DEL NAVEGADOR EN LA URL PÚBLICA DEL ALB Y SALIDA DE kubectl describe ingress -n andes-prod]`

### Fase 7 · Escalado automático (HPA)
- **Manifiesto y carga:** `k8s/08-hpa-api.yaml` (min 2, max 6, target CPU 60 %) y `load-test/load-test.js` (prueba > 3 minutos).
- `[PEGAR SALIDA DE kubectl get hpa -n andes-prod -w MOSTRANDO SUBIDA DE 2 → 6 REPLICAS Y BAJADA POSTERIOR + RESUMEN DE k6]`

### Fase 8 · Actualización sin cortes y rollback
- **Script:** `scripts/test-rolling-and-rollback.ps1` (`RollingUpdate` con `maxUnavailable: 0` y `maxSurge: 1`).
  1. Despliegue de `v1.1.0` mientras corre bucle `curl`/HTTP contra `/api/health` con **0 cortes**.
  2. Despliegue intencional de `v1.2.0-broken` → pod en `ErrImagePull`/`ImagePullBackOff`, diagnosticado con `kubectl describe pod`.
  3. Reversión con `kubectl rollout undo deployment/api -n andes-prod` y verificación con `kubectl rollout history`.
- `[PEGAR SALIDA DEL BUCLE SIN ERRORES, POD EN ErrImagePull CON DIAGNÓSTICO Y kubectl rollout history]`

### Fase 9 · CI/CD, observabilidad y limpieza
- **Pipeline:** `.github/workflows/deploy-api.yml` (push a `main` → OIDC `AWS_ROLE_ARN` → build & push ECR → `kubectl set image` + `rollout status`).
- **Observabilidad:** addon `amazon-cloudwatch-observability` con IRSA enviando logs estructurados JSON a CloudWatch Logs.
- **Limpieza:** ejecución de `scripts/destroy-all.ps1` y verificación de 0 ALB, 0 NAT Gateway y 0 volúmenes EBS huérfanos.
- `[PEGAR CAPTURA DE GITHUB ACTIONS VERDE, LOGS DE LA API EN CLOUDWATCH Y SALIDA DE terraform destroy + CONSOLA VACÍA]`

---

## 3. Respuestas a las Preguntas de Comprensión

### 1. ¿Por qué los nodos están en subredes privadas y qué función cumple el NAT Gateway? ¿Qué dejaría de funcionar si lo eliminas con el clúster activo?
Colocar los nodos worker en subredes privadas elimina la exposición directa de las instancias EC2 a Internet (sin IP pública asignada), reduciendo drásticamente la superficie de ataque: el único punto de entrada permitido es el ALB público en las subredes públicas.  
El **NAT Gateway** permite que esos nodos privados inicien conexiones salientes hacia Internet (tráfico unidireccional de salida) sin permitir conexiones entrantes no solicitadas.  
Si se elimina el NAT Gateway con el clúster activo, los pods y nodos pierden salida a Internet y a los endpoints públicos de AWS (salvo que existan VPC Endpoints): fallaría la descarga (`docker pull`) de nuevas imágenes desde ECR o Docker Hub, el envío de métricas y logs hacia CloudWatch, la descarga de paquetes externos y las llamadas salientes de los controladores hacia las APIs públicas de AWS.

### 2. Quita los `requests` de CPU del Deployment de `api`. ¿El HPA sigue escalando? Explica por qué y demuéstralo.
**No, el HPA deja de escalar.** El `HorizontalPodAutoscaler` en modo `Utilization` (`averageUtilization: 60`) calcula el porcentaje de uso mediante la fórmula `uso_actual_cpu / requests_cpu`. Sin `resources.requests.cpu` definido en el contenedor, el controlador del HPA no tiene denominador para calcular el porcentaje de utilización, reportando `TARGETS: <unknown>/60%` y registrando el evento `FailedGetResourceMetric` (`missing request for cpu`).
- **Comando de demostración:** quitar temporalmente `requests.cpu` en `api`, ejecutar `kubectl get hpa -n andes-prod` y `kubectl describe hpa api-hpa -n andes-prod`, y luego restaurar el manifiesto.
- `[PEGAR SALIDA REAL DE kubectl get hpa / describe hpa MOSTRANDO <unknown>/60% Y FailedGetResourceMetric]`

### 3. Borra el pod de la base de datos. ¿Se pierden los productos? ¿Qué objetos de Kubernetes lo evitan y cómo?
**No se pierden los productos.** Al ejecutar `kubectl delete pod db-0 -n andes-prod`, Kubernetes recrea automáticamente el pod `db-0` y, al volver a consultar `GET /api/products`, todos los registros siguen intactos.  
Esto ocurre gracias a cuatro objetos coordinados:
1. **StatefulSet (`db`):** mantiene la identidad estable `db-0` y garantiza 1 réplica activa recreando el pod tras su eliminación.
2. **PersistentVolumeClaim (`postgres-data-db-0`):** reserva de forma persistente 5 Gi vinculada al nombre estable del pod en el StatefulSet.
3. **StorageClass (`gp3`) + EBS CSI Driver:** aprovisiona el **PersistentVolume (PV)** respaldado por un volumen real **Amazon EBS** cuyo ciclo de vida es independiente del pod; cuando el nuevo `db-0` arranca, el volumen EBS se vuelve a montar en `/var/lib/postgresql/data`.
- `[PEGAR SALIDA DE: crear producto → kubectl delete pod db-0 -n andes-prod → esperar Running → GET /api/products con el producto persistido]`

### 4. ¿Qué diferencia hay entre `readinessProbe` y `livenessProbe`? ¿Qué pasaría en tu aplicación si configuras mal cada una?
- **`readinessProbe`** (`/api/ready`) verifica si el contenedor está listo para recibir tráfico (en nuestra API valida `SELECT 1` contra PostgreSQL). Si falla, Kubernetes retira la IP del pod de los `Endpoints` del Service/ALB **sin reiniciar** el contenedor.
- **`livenessProbe`** (`/api/health`) verifica si el proceso sigue vivo y sin bloqueos (deadlock). Si falla repetidamente, kubelet **mata y reinicia** el contenedor.
- **Impacto de una mala configuración:**
  - Si `readinessProbe` está mal configurada (ej. ruta inexistente o demasiado lenta sin `initialDelaySeconds`), el pod queda `Running 0/1 Ready`, nunca entra al ALB y durante un RollingUpdate el despliegue se bloquea devolviendo `503` si no hay réplicas listas.
  - Si `livenessProbe` está mal configurada (ej. apunta a la BD externa en vez de salud local o tiene timeout muy corto), una breve lentitud de PostgreSQL provoca reinicios en cascada (`CrashLoopBackOff`) de todos los pods de la API simultáneamente, empeorando el incidente.

### 5. ¿Por qué usar IRSA (o Pod Identity) y OIDC en lugar de llaves de acceso de AWS, tanto en el clúster como en el pipeline?
Las llaves estáticas (`AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY`) no caducan automáticamente, pueden filtrarse en repositorios o logs y suelen acumular permisos excesivos.  
- Con **IRSA** en EKS, cada `ServiceAccount` obtiene credenciales temporales STS (válidas minutos/horas) intercambiando su token JWT firmado por el emisor OIDC del clúster; así el `aws-load-balancer-controller` solo tiene permisos de ALB y el `ebs-csi-driver` solo de EBS (mínimo privilegio por pod, no compartido a nivel de nodo EC2).
- Con **OIDC en GitHub Actions**, AWS confía únicamente en tokens efímeros emitidos por `token.actions.githubusercontent.com` restringidos por condición `sub` exclusivamente a `repo:HugoFernandezDev/andes-eks-fernandez:ref:refs/heads/main`, eliminando secretos estáticos de larga duración.

### 6. ¿Cuánto costaría tu ambiente encendido 24/7 durante un mes y qué dos cambios harías para reducir ese costo?
Estimación mensual 24/7 (730 h) en `us-east-1` (AWS Pricing Calculator):

| Servicio AWS | Configuración | Costo mensual estimado (USD) |
|---|---|---:|
| Amazon EKS Control Plane | 1 clúster (`$0.10/h × 730 h`) | `$73.00` |
| EC2 Worker Nodes | 2 × `c7i-flex.large` On-Demand (~`$0.085/h × 2 × 730 h`) | `$124.10` |
| NAT Gateway | 1 NAT GW (`$0.045/h × 730 h`) + ~5 GB procesados | `$33.08` |
| Application Load Balancer | 1 ALB (`$0.0225/h × 730 h`) + 1 LCU estimado | `$22.27` |
| Amazon EBS (`gp3`) | 2 discos de nodo (30 GiB) + 1 PVC PostgreSQL (5 GiB) | `$5.20` |
| Amazon ECR + CloudWatch Logs | ~2 GB imágenes + ~2 GB logs/métricas | `$3.00` |
| **Total estimado 24/7 (sin Free Tier)** | **~`$7.35/día` (o ~`$5/día` con créditos/free tier EC2)** | **`$260.65 / mes`** |

> `[PEGAR CAPTURA DE AWS PRICING CALCULATOR]`

**Dos cambios concretos para reducir el costo:**
1. **Usar instancias Spot / Savings Plans o Karpenter con consolidación** para los nodos worker (ahorro de 60 %–70 % en cómputo EC2) y escalar a 0 fuera de horario en entornos no productivos.
2. **Reemplazar el NAT Gateway por VPC Endpoints (Gateway para S3 + Interface para ECR/CloudWatch) o compartir un único clúster/ALB entre múltiples entornos mediante namespaces**, eliminando los `$33/mes` fijos del NAT Gateway y evitando pagar `$73/mes` por múltiples planos de control EKS.

---

## 4. Problemas Encontrados y Soluciones Aplicadas

1. **Directorio `lost+found` en volúmenes EBS `ext4` con PostgreSQL:** Al montar un volumen EBS nuevo directamente en `/var/lib/postgresql/data`, `initdb` falla porque el directorio no está vacío (`lost+found`). **Solución:** se configuró la variable `PGDATA=/var/lib/postgresql/data/pgdata` en `k8s/03-db-statefulset.yaml`.
2. **Contenedores sin privilegios de `root`:** Nginx oficial escucha en el puerto privilegiado `80` como `root`. **Solución:** se utilizó `nginxinc/nginx-unprivileged:1.27-alpine` escuchando en el puerto `8080` con `USER 101:101` y en la API un usuario dedicado `appuser` (`UID 1001`) con `readOnlyRootFilesystem: true`.
3. **Prevención de ALB y volúmenes EBS huérfanos en `terraform destroy`:** Destruir Terraform mientras el `Ingress` sigue activo deja el ALB bloqueando la eliminación de la VPC/subredes. **Solución:** se automatizó `scripts/destroy-all.ps1` para eliminar el `Ingress` y el namespace `andes-prod` (y esperar la liberación del ALB y PVC) antes de ejecutar `terraform destroy`.
