resource "aws_iam_role" "application" {
  name_prefix = "school-app-"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}
resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.application.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}
resource "aws_iam_instance_profile" "application" {
  name_prefix = "school-app-"
  role        = aws_iam_role.application.name
  depends_on  = [aws_iam_role_policy_attachment.ssm]
}
