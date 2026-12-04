# Diagrama de Arquitectura — Andes Market en Amazon EKS

```mermaid
flowchart TB
    Internet["Usuarios (Internet)"]
    GitHub["GitHub Actions (CI/CD)<br/>Autenticación OIDC sin llaves fijas"]
    ECR["Amazon ECR<br/>andes-market/frontend & api<br/>(Scan on Push)"]
    CW["Amazon CloudWatch<br/>Container Insights & Logs"]

    subgraph AWS["AWS Cloud · us-east-2 · VPC 10.0.0.0/16 (2 AZs: us-east-2a, us-east-2b)"]
        IGW["Internet Gateway"]

        subgraph Public["Subredes Públicas (10.0.1.0/24, 10.0.2.0/24)<br/>Tag: kubernetes.io/role/elb=1"]
            ALB["Application Load Balancer (ALB)<br/>Ingress internet-facing<br/>/ → frontend · /api → api"]
            NAT["Single NAT Gateway<br/>Salida a Internet (ahorro créditos)"]
        end

        subgraph Private["Subredes Privadas (10.0.11.0/24, 10.0.12.0/24)<br/>Tag: kubernetes.io/role/internal-elb=1"]
            subgraph EKS["Amazon EKS · andes-eks-fernandez (K8s 1.35)<br/>2 nodos c7i-flex.large (min 1, max 3) · OIDC/IRSA"]
                subgraph NS["Namespace: andes-prod"]
                    FE["Deployment: frontend<br/>Nginx unprivileged (UID 101)<br/>2 réplicas · ClusterIP :80"]
                    API["Deployment: api<br/>Node.js Express (UID 1001)<br/>HPA 2 → 6 pods (CPU 60%)<br/>RollingUpdate maxUnavailable=0"]
                    CM["ConfigMap: api-config"]
                    SEC["Secret: db-secret"]
                    DB["StatefulSet: db<br/>PostgreSQL 16 (1 réplica)<br/>Headless Service :5432"]
                    PVC["PVC 5 Gi (StorageClass gp3)<br/>Volumen Amazon EBS cifrado"]
                end
                ADDONS["Complementos (kube-system / amazon-cloudwatch)<br/>metrics-server · AWS LB Controller (IRSA)<br/>EBS CSI Driver (IRSA) · CloudWatch Observability"]
            end
        end
    end

    Internet --> IGW --> ALB
    ALB -->|"Ruta /"| FE
    ALB -->|"Ruta /api"| API
    FE -.->|"Fetch /api/products"| ALB
    API --> DB
    CM -.-> API
    SEC -.-> API
    SEC -.-> DB
    DB --- PVC

    EKS -->|"Tráfico saliente (pull ECR / APIs AWS)"| NAT --> IGW
    GitHub -->|"OIDC AssumeRoleWithWebIdentity + docker push"| ECR
    GitHub -->|"OIDC kubectl set image (andes-prod)"| EKS
    EKS -.->|"Image pull"| ECR
    ADDONS -.->|"Métricas y logs"| CW
```
