# EKS Cluster
resource "aws_eks_cluster" "complaintbox" {
  name     = var.cluster_name
  role_arn = var.cluster_role_arn
  version  = var.kubernetes_version

  access_config {
    authentication_mode = "API_AND_CONFIG_MAP"
  }
  vpc_config {
    subnet_ids = aws_subnet.public[*].id

    endpoint_private_access = true
    endpoint_public_access  = true

    public_access_cidrs = var.cluster_endpoint_public_access_cidrs
  }

  tags = local.common_tags

  depends_on = [
    aws_route_table_association.public
  ]
}

# EKS Managed Node Group
resource "aws_eks_node_group" "complaintbox" {
  cluster_name    = aws_eks_cluster.complaintbox.name
  node_group_name = "${var.cluster_name}-nodes"
  node_role_arn   = var.node_role_arn

  subnet_ids = aws_subnet.public[*].id

  instance_types = [var.node_instance_type]
  capacity_type  = "ON_DEMAND"
  disk_size      = 20

  scaling_config {
    desired_size = var.node_desired_size
    min_size     = var.node_min_size
    max_size     = var.node_max_size
  }

  update_config {
    max_unavailable = 1
  }

  labels = {
    Project = var.project_name
  }

  tags = local.common_tags

  depends_on = [
    aws_eks_cluster.complaintbox
  ]
}

# AWS EBS CSI Driver
resource "aws_eks_addon" "ebs_csi_driver" {
  cluster_name = aws_eks_cluster.complaintbox.name
  addon_name   = "aws-ebs-csi-driver"

  depends_on = [
    aws_eks_node_group.complaintbox
  ]
}

resource "aws_eks_access_entry" "jenkins" {
  cluster_name  = aws_eks_cluster.complaintbox.name
  principal_arn = "arn:aws:iam::658469473117:role/JenkinsEC2Role"
  type          = "STANDARD"
}

resource "aws_eks_access_policy_association" "jenkins_admin" {
  cluster_name  = aws_eks_cluster.complaintbox.name
  principal_arn = aws_eks_access_entry.jenkins.principal_arn
  policy_arn    = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"

  access_scope {
    type = "cluster"
  }
}