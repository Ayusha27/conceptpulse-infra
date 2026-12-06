terraform {
  required_version = ">= 1.5.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.4"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

# Latest Ubuntu 22.04 LTS AMI in ap-south-1
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# 1. Amazon S3 Archive Bucket (DB Backups & Lambda Alert Snapshots)
resource "random_id" "bucket_suffix" {
  byte_length = 4
}

resource "aws_s3_bucket" "conceptpulse_archives" {
  bucket        = "${var.project_name}-archives-${random_id.bucket_suffix.hex}"
  force_destroy = true

  tags = {
    Name = "${var.project_name}-archives"
  }
}

resource "aws_s3_bucket_public_access_block" "block_public" {
  bucket                  = aws_s3_bucket.conceptpulse_archives.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "sse" {
  bucket = aws_s3_bucket.conceptpulse_archives.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "expire_old_backups" {
  bucket = aws_s3_bucket.conceptpulse_archives.id
  rule {
    id     = "cleanup-30d"
    status = "Enabled"
    expiration {
      days = 30
    }
  }
}

# 2. IAM Role & Instance Profile for EC2 -> S3 Backups
resource "aws_iam_role" "ec2_s3_role" {
  name = "${var.project_name}-ec2-s3-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy" "ec2_s3_policy" {
  name = "${var.project_name}-ec2-s3-policy"
  role = aws_iam_role.ec2_s3_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["s3:PutObject", "s3:GetObject", "s3:ListBucket"]
      Resource = [
        aws_s3_bucket.conceptpulse_archives.arn,
        "${aws_s3_bucket.conceptpulse_archives.arn}/*"
      ]
    }]
  })
}

resource "aws_iam_instance_profile" "ec2_profile" {
  name = "${var.project_name}-ec2-profile"
  role = aws_iam_role.ec2_s3_role.name
}

# 3. Security Group
resource "aws_security_group" "conceptpulse_sg" {
  name        = "${var.project_name}-sg"
  description = "Allow web, observability, and SSH traffic for ConceptPulse"

  ingress {
    description = "HTTP Nginx Frontend"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "Grafana Dashboard"
    from_port   = 3000
    to_port     = 3000
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "Prometheus UI"
    from_port   = 9090
    to_port     = 9090
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "SSH Access"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.project_name}-sg"
  }
}

# 4. EC2 Host with 2GB Swap, Docker Compose Stack & Nightly S3 DB Backup Cron
resource "aws_instance" "conceptpulse_host" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  key_name               = var.key_name
  vpc_security_group_ids = [aws_security_group.conceptpulse_sg.id]
  iam_instance_profile   = aws_iam_instance_profile.ec2_profile.name

  root_block_device {
    volume_size = 20
    volume_type = "gp3"
  }

  user_data = <<-EOF
              #!/bin/bash
              set -e

              # Add 2GB Swap so t2.micro (1GB RAM) builds React/Docker smoothly
              fallocate -l 2G /swapfile
              chmod 600 /swapfile
              mkswap /swapfile
              swapon /swapfile
              echo '/swapfile none swap sw 0 0' >> /etc/fstab

              # Install Docker, Docker Compose plugin, Git & AWS CLI
              apt-get update -y
              apt-get install -y ca-certificates curl gnupg git awscli
              install -m 0755 -d /etc/apt/keyrings
              curl -fsSL https://download.docker.com/linux/ubuntu/gpg | gpg --dearmor -o /etc/apt/keyrings/docker.gpg
              chmod a+r /etc/apt/keyrings/docker.gpg
              echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "$VERSION_CODENAME") stable" > /etc/apt/sources.list.d/docker.list
              apt-get update -y
              apt-get install -y docker-ce docker-ce-cli containerd.io docker-compose-plugin
              usermod -aG docker ubuntu

              # Clone all 3 ConceptPulse repositories & launch stack
              mkdir -p /home/ubuntu/conceptpulse
              cd /home/ubuntu/conceptpulse
              git clone ${var.frontend_repo_url}
              git clone ${var.backend_repo_url}
              git clone ${var.infra_repo_url}
              chown -R ubuntu:ubuntu /home/ubuntu/conceptpulse

              cd /home/ubuntu/conceptpulse/conceptpulse-infra
              docker compose up -d --build

              # Schedule daily 2 AM UTC PostgreSQL backup to S3
              echo "0 2 * * * root docker exec conceptpulse-db pg_dump -U pulseuser conceptpulsedb | gzip | aws s3 cp - s3://${aws_s3_bucket.conceptpulse_archives.id}/db-backups/pulse-\$(date +\%F).sql.gz" > /etc/cron.d/conceptpulse-backup
              chmod 644 /etc/cron.d/conceptpulse-backup
              EOF

  tags = {
    Name = "${var.project_name}-3tier-host"
  }
}

# 5. CloudWatch CPU Utilization Alarm
resource "aws_cloudwatch_metric_alarm" "high_cpu" {
  alarm_name          = "${var.project_name}-high-cpu"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "CPUUtilization"
  namespace           = "AWS/EC2"
  period              = 60
  statistic           = "Average"
  threshold           = 75
  alarm_description   = "Triggers when ConceptPulse EC2 CPU exceeds 75%"

  dimensions = {
    InstanceId = aws_instance.conceptpulse_host.id
  }
}

# 6. Serverless Lambda Watchdog + EventBridge 5-Min Schedule
data "archive_file" "watchdog_zip" {
  type        = "zip"
  source_file = "${path.module}/../lambda/pulse_watchdog.py"
  output_path = "${path.module}/pulse_watchdog.zip"
}

resource "aws_iam_role" "lambda_role" {
  name = "${var.project_name}-watchdog-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "lambda_logs" {
  role       = aws_iam_role.lambda_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_iam_role_policy" "lambda_s3_put" {
  name = "${var.project_name}-lambda-s3-put"
  role = aws_iam_role.lambda_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["s3:PutObject"]
      Resource = "${aws_s3_bucket.conceptpulse_archives.arn}/*"
    }]
  })
}

resource "aws_lambda_function" "pulse_watchdog" {
  filename         = data.archive_file.watchdog_zip.output_path
  function_name    = "${var.project_name}-health-watchdog"
  role             = aws_iam_role.lambda_role.arn
  handler          = "pulse_watchdog.handler"
  source_code_hash = data.archive_file.watchdog_zip.output_base64sha256
  runtime          = "python3.11"
  timeout          = 10

  environment {
    variables = {
      TARGET_EC2_IP  = aws_instance.conceptpulse_host.public_ip
      ARCHIVE_BUCKET = aws_s3_bucket.conceptpulse_archives.id
    }
  }
}

resource "aws_cloudwatch_event_rule" "every_five_minutes" {
  name                = "${var.project_name}-watchdog-schedule"
  description         = "Invoke ConceptPulse Lambda watchdog every 5 minutes"
  schedule_expression = "rate(5 minutes)"
}

resource "aws_cloudwatch_event_target" "watchdog_target" {
  rule      = aws_cloudwatch_event_rule.every_five_minutes.name
  target_id = "ConceptPulseWatchdog"
  arn       = aws_lambda_function.pulse_watchdog.arn
}

resource "aws_lambda_permission" "allow_eventbridge" {
  statement_id  = "AllowExecutionFromEventBridge"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.pulse_watchdog.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.every_five_minutes.arn
}