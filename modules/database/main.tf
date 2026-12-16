resource "aws_db_subnet_group" "private" {
  name_prefix = "school-db-"
  subnet_ids  = var.subnet_ids
}

resource "aws_db_instance" "wordpress" {
  identifier_prefix           = "school-mysql-"
  engine                      = "mysql"
  engine_version              = var.settings.engine_version
  instance_class              = var.settings.instance_class
  allocated_storage           = var.settings.allocated_storage
  storage_type                = "gp3"
  storage_encrypted           = true
  multi_az                    = true
  publicly_accessible         = false
  port                        = 3306
  db_subnet_group_name        = aws_db_subnet_group.private.name
  vpc_security_group_ids      = [var.security_group_id]
  db_name                     = var.settings.name
  username                    = "schooladmin"
  manage_master_user_password = true
  backup_retention_period     = 7
  deletion_protection         = true
  skip_final_snapshot         = false
  final_snapshot_identifier   = "${aws_db_subnet_group.private.name}-final"
  copy_tags_to_snapshot       = true
}

resource "aws_secretsmanager_secret" "application" {
  name_prefix             = "school/wordpress-"
  description             = "Dedicated WordPress MySQL login"
  recovery_window_in_days = 30
}

ephemeral "aws_secretsmanager_random_password" "application" {
  password_length     = 40
  exclude_punctuation = true
  include_space       = false
}

resource "aws_secretsmanager_secret_version" "application" {
  secret_id = aws_secretsmanager_secret.application.id
  secret_string_wo = jsonencode({
    username = "wordpress_app"
    password = ephemeral.aws_secretsmanager_random_password.application.random_password
  })
  secret_string_wo_version = 1
}
