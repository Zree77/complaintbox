variable "aws_region" {
  description = "AWS deployment region"
  type        = string
  default     = "ap-south-1"
}

variable "project_name" {
  description = "Project name"
  type        = string
  default     = "ComplaintBox"
}

variable "cluster_name" {
  description = "EKS cluster name"
  type        = string
  default     = "complaintbox-eks"
}

variable "kubernetes_version" {
  description = "EKS Kubernetes version"
  type        = string
  default     = "1.37"
}

variable "vpc_cidr" {
  description = "VPC CIDR block"
  type        = string
  default     = "10.0.0.0/16"
}

variable "availability_zone_count" {
  description = "Number of Availability Zones"
  type        = number
  default     = 2
}

variable "cluster_role_arn" {
  description = "Existing EKS cluster IAM role"
  type        = string
  default     = "arn:aws:iam::658469473117:role/ComplaintBox-EKS-Cluster-Role"
}

variable "node_role_arn" {
  description = "Existing EKS worker node IAM role"
  type        = string
  default     = "arn:aws:iam::658469473117:role/ComplaintBox-EKS-Node-Role"
}

variable "node_instance_type" {
  description = "EC2 instance type for EKS worker nodes"
  type        = string
  default     = "t3.medium"
}

variable "node_desired_size" {
  description = "Desired number of worker nodes"
  type        = number
  default     = 1
}

variable "node_min_size" {
  description = "Minimum number of worker nodes"
  type        = number
  default     = 1
}

variable "node_max_size" {
  description = "Maximum number of worker nodes"
  type        = number
  default     = 2
}

variable "cluster_endpoint_public_access_cidrs" {
  description = "CIDR ranges allowed to reach the public Kubernetes API endpoint"
  type        = list(string)
  default     = ["103.66.76.71/32"]
}