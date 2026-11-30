output "cluster_name" {
  description = "EKS cluster name"
  value       = aws_eks_cluster.complaintbox.name
}

output "cluster_endpoint" {
  description = "EKS Kubernetes API endpoint"
  value       = aws_eks_cluster.complaintbox.endpoint
}

output "cluster_version" {
  description = "Kubernetes version"
  value       = aws_eks_cluster.complaintbox.version
}

output "vpc_id" {
  description = "VPC ID"
  value       = aws_vpc.complaintbox.id
}

output "public_subnet_ids" {
  description = "Public subnet IDs"
  value       = aws_subnet.public[*].id
}

output "node_group_name" {
  description = "EKS managed node group name"
  value       = aws_eks_node_group.complaintbox.node_group_name
}