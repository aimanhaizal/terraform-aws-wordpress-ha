resource "aws_efs_file_system" "content" {
  encrypted = true
  tags      = { Name = "school-wp-content" }
}

resource "aws_efs_mount_target" "application" {
  count           = 2
  file_system_id  = aws_efs_file_system.content.id
  subnet_id       = var.subnet_ids[count.index]
  security_groups = [var.security_group_id]
}

resource "aws_efs_access_point" "content" {
  file_system_id = aws_efs_file_system.content.id
  posix_user {
    uid = 33
    gid = 33
  }
  root_directory {
    path = "/wp-content"
    creation_info {
      owner_uid   = 33
      owner_gid   = 33
      permissions = "0750"
    }
  }
}

resource "aws_efs_file_system_policy" "transport" {
  file_system_id = aws_efs_file_system.content.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "AllowContentViaTLS"
        Effect    = "Allow"
        Principal = { AWS = var.role_arn }
        Action    = ["elasticfilesystem:ClientMount", "elasticfilesystem:ClientWrite"]
        Resource  = aws_efs_file_system.content.arn
        Condition = {
          Bool         = { "aws:SecureTransport" = "true", "elasticfilesystem:AccessedViaMountTarget" = "true" }
          StringEquals = { "elasticfilesystem:AccessPointArn" = aws_efs_access_point.content.arn }
        }
      },
      {
        Sid       = "DenyPlaintext"
        Effect    = "Deny"
        Principal = "*"
        Action    = ["elasticfilesystem:ClientMount", "elasticfilesystem:ClientWrite", "elasticfilesystem:ClientRootAccess"]
        Resource  = aws_efs_file_system.content.arn
        Condition = { BoolIfExists = { "aws:SecureTransport" = "false" } }
      },
      {
        Sid       = "DenyOtherOrMissingAccessPoint"
        Effect    = "Deny"
        Principal = "*"
        Action    = ["elasticfilesystem:ClientMount", "elasticfilesystem:ClientWrite", "elasticfilesystem:ClientRootAccess"]
        Resource  = aws_efs_file_system.content.arn
        Condition = { StringNotEqualsIfExists = { "elasticfilesystem:AccessPointArn" = aws_efs_access_point.content.arn } }
      },
      {
        Sid       = "DenyRoot"
        Effect    = "Deny"
        Principal = "*"
        Action    = "elasticfilesystem:ClientRootAccess"
        Resource  = aws_efs_file_system.content.arn
      }
    ]
  })
}
