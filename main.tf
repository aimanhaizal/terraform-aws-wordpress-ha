module "network" {
  source             = "./modules/network"
  availability_zones = var.availability_zones
  subnet_cidrs       = var.subnet_cidrs
}
module "security" {
  source = "./modules/security"
  vpc_id = module.network.vpc_id
}
module "database" {
  source            = "./modules/database"
  subnet_ids        = module.network.database_subnet_ids
  security_group_id = module.security.security_group_ids.rds
  settings          = var.database
}
module "storage" {
  source            = "./modules/storage"
  role_arn          = module.security.role_arn
  subnet_ids        = module.network.application_subnet_ids
  security_group_id = module.security.security_group_ids.efs
}

resource "aws_iam_role_policy" "application" {
  name = "read-wordpress-credentials"
  role = module.security.role_name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "secretsmanager:GetSecretValue"
      Resource = module.database.application_secret_arn
    }]
  })
}

resource "aws_secretsmanager_secret" "authentication" {
  name_prefix             = "school/auth-"
  description             = "WordPress shared key derivation seed"
  recovery_window_in_days = 30
}
ephemeral "aws_secretsmanager_random_password" "seed" {
  password_length     = 80
  exclude_punctuation = true
  include_space       = false
}
resource "aws_secretsmanager_secret_version" "authentication" {
  secret_id                = aws_secretsmanager_secret.authentication.id
  secret_string_wo         = ephemeral.aws_secretsmanager_random_password.seed.random_password
  secret_string_wo_version = 1
}
resource "aws_iam_role_policy" "authentication" {
  name = "read-wordpress-authentication"
  role = module.security.role_name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "secretsmanager:GetSecretValue"
      Resource = aws_secretsmanager_secret.authentication.arn
    }]
  })
}

module "cdn" {
  source          = "./modules/cdn"
  origin_hostname = var.origin_hostname
  origin_token    = var.origin_token

}

module "compute" {
  source                 = "./modules/compute"
  certificate_arn        = var.certificate_arn
  origin_token           = var.origin_token
  instance_type          = var.instance_type
  application_enabled    = var.application_enabled
  region                 = var.aws_region
  site_domain            = module.cdn.domain
  auth_secret_arn        = aws_secretsmanager_secret.authentication.arn
  vpc_id                 = module.network.vpc_id
  public_subnet_ids      = module.network.public_subnet_ids
  application_subnet_ids = module.network.application_subnet_ids
  instance_profile_name  = module.security.instance_profile_name
  security_group_ids     = module.security.security_group_ids
  database_name          = module.database.database_name
  database_endpoint      = module.database.database_endpoint
  application_secret_arn = module.database.application_secret_arn
  efs_id                 = module.storage.efs_id
  access_point_id        = module.storage.access_point_id
  depends_on = [
    module.network, module.security, module.storage, module.database,
    aws_iam_role_policy.application, aws_iam_role_policy.authentication,
    aws_secretsmanager_secret_version.authentication
  ]
}

