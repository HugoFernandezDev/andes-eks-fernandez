output "vpc_id" {
  description = "ID de la VPC creada"
  value       = module.vpc.vpc_id
}

output "public_subnet_ids" {
  description = "IDs de las 2 subredes públicas (ALB + NAT Gateway)"
  value       = module.vpc.public_subnets
}

output "private_subnet_ids" {
  description = "IDs de las 2 subredes privadas (Nodos EKS)"
  value       = module.vpc.private_subnets
}

output "nat_gateway_public_ips" {
  description = "IP pública del único NAT Gateway"
  value       = module.vpc.nat_public_ips
}

output "cluster_name" {
  description = "Nombre del clúster Amazon EKS"
  value       = module.eks.cluster_name
}

output "cluster_endpoint" {
  description = "Endpoint del plano de control de Amazon EKS"
  value       = module.eks.cluster_endpoint
}

output "oidc_provider_arn" {
  description = "ARN del proveedor OIDC del clúster EKS (IRSA)"
  value       = module.eks.oidc_provider_arn
}

output "alb_controller_role_arn" {
  description = "ARN del rol IRSA para AWS Load Balancer Controller"
  value       = module.alb_controller_irsa.iam_role_arn
}

output "ebs_csi_role_arn" {
  description = "ARN del rol IRSA para EBS CSI Driver"
  value       = module.ebs_csi_irsa.iam_role_arn
}

output "github_actions_role_arn" {
  description = "ARN del rol OIDC para configurar en el secreto/variable AWS_ROLE_ARN de GitHub Actions"
  value       = aws_iam_role.github_actions.arn
}

output "ecr_frontend_repository_url" {
  description = "URL del repositorio ECR para frontend"
  value       = aws_ecr_repository.frontend.repository_url
}

output "ecr_api_repository_url" {
  description = "URL del repositorio ECR para api"
  value       = aws_ecr_repository.api.repository_url
}

output "configure_kubectl_command" {
  description = "Comando para configurar kubeconfig local"
  value       = "aws eks update-kubeconfig --region ${var.aws_region} --name ${module.eks.cluster_name}"
}
