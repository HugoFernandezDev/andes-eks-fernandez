module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 20.31"

  cluster_name    = var.cluster_name
  cluster_version = var.cluster_version

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnets

  # Acceso al API server desde kubectl / GitHub Actions; los nodos permanecen 100% privados
  cluster_endpoint_public_access  = true
  cluster_endpoint_private_access = true

  # Proveedor OIDC habilitado para IRSA (mínimo privilegio por ServiceAccount)
  enable_irsa                              = true
  enable_cluster_creator_admin_permissions = true

  # Autorización de mínimo privilegio para GitHub Actions OIDC en el namespace andes-prod
  access_entries = {
    github_actions = {
      principal_arn = aws_iam_role.github_actions.arn
      policy_associations = {
        andes_prod_edit = {
          policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSEditPolicy"
          access_scope = {
            type       = "namespace"
            namespaces = ["andes-prod"]
          }
        }
      }
    }
  }

  eks_managed_node_groups = {
    andes_nodes = {
      name           = "andes-nodes"
      ami_type       = "AL2023_x86_64_STANDARD"
      instance_types = [var.node_instance_type]

      min_size     = var.node_min_size
      max_size     = var.node_max_size
      desired_size = var.node_desired_size

      disk_size  = 30
      subnet_ids = module.vpc.private_subnets

      labels = {
        workload = "andes-market"
      }
    }
  }

  cluster_addons = {
    coredns = {
      most_recent = true
    }
    kube-proxy = {
      most_recent = true
    }
    vpc-cni = {
      most_recent = true
    }
  }
}

# Addons con IRSA declarados fuera del módulo EKS para evitar dependencia circular con el proveedor OIDC
resource "aws_eks_addon" "ebs_csi" {
  cluster_name             = module.eks.cluster_name
  addon_name               = "aws-ebs-csi-driver"
  service_account_role_arn = module.ebs_csi_irsa.iam_role_arn

  depends_on = [
    module.eks,
    module.ebs_csi_irsa,
  ]
}

resource "aws_eks_addon" "cloudwatch_observability" {
  cluster_name             = module.eks.cluster_name
  addon_name               = "amazon-cloudwatch-observability"
  service_account_role_arn = module.cloudwatch_irsa.iam_role_arn

  depends_on = [
    module.eks,
    module.cloudwatch_irsa,
  ]
}
