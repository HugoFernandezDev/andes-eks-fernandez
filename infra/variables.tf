variable "aws_region" {
  description = "Región AWS para desplegar la infraestructura de Andes Market"
  type        = string
  default     = "us-east-2"
}

variable "cluster_name" {
  description = "Nombre del clúster Amazon EKS"
  type        = string
  default     = "andes-eks-fernandez"
}

variable "cluster_version" {
  description = "Versión de Kubernetes con soporte estándar vigente en Amazon EKS"
  type        = string
  default     = "1.35"
}

variable "student_tag" {
  description = "Valor de la etiqueta obligatoria Alumno=<apellido-nombre>"
  type        = string
  default     = "fernandez-hugo"
}

variable "vpc_cidr" {
  description = "Bloque CIDR de la VPC principal"
  type        = string
  default     = "10.0.0.0/16"
}

variable "availability_zones" {
  description = "Dos zonas de disponibilidad para alta disponibilidad"
  type        = list(string)
  default     = ["us-east-2a", "us-east-2b"]
}

variable "node_instance_type" {
  description = "Tipo de instancia elegible en capa gratuita (solo c7i-flex.large o t3.small)"
  type        = string
  default     = "c7i-flex.large"

  validation {
    condition     = contains(["c7i-flex.large", "t3.small"], var.node_instance_type)
    error_message = "Por regla de costos de AP7, solo se permite c7i-flex.large o t3.small."
  }
}

variable "node_desired_size" {
  description = "Número deseado de nodos worker"
  type        = number
  default     = 2
}

variable "node_min_size" {
  description = "Número mínimo de nodos worker"
  type        = number
  default     = 1
}

variable "node_max_size" {
  description = "Número máximo de nodos worker"
  type        = number
  default     = 3
}

variable "github_repository" {
  description = "Repositorio GitHub (owner/repo) autorizado a desplegar mediante OIDC"
  type        = string
  default     = "HugoFernandezDev/andes-eks-fernandez"
}

variable "create_github_oidc_provider" {
  description = "Crear el proveedor OIDC de GitHub en IAM (poner false si ya existe en la cuenta AWS)"
  type        = bool
  default     = true
}

variable "budget_alert_email" {
  description = "Correo para alertas del AWS Budget de 10 USD (dejar vacío para omitir correo)"
  type        = string
  default     = ""
}
