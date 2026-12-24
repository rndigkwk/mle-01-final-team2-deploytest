# 필요한 날 켜고 매일 18시에 자동으로 꺼지는 테스트 서버. 운영(infra/terraform)과 VPC·상태 파일을 나눠 서로 건드리지 않는다.
# 순서는 docs/guides/RUNBOOK_AWS테스트서버_v0.1.md
terraform {
  required_version = ">= 1.6"
  required_providers {
    aws = { source = "hashicorp/aws", version = "6.73.0" }
  }
}

provider "aws" {
  region = var.region
  default_tags {
    tags = { Project = "jiwongak-test" }
  }
}

data "aws_caller_identity" "me" {}

data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical
  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }
}

resource "aws_vpc" "main" {
  cidr_block           = "10.30.0.0/16"
  enable_dns_hostnames = true
  tags                 = { Name = "jiwongak-test" }
}

resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id
  tags   = { Name = "jiwongak-test" }
}

resource "aws_subnet" "public" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = "10.30.1.0/24"
  availability_zone = "${var.region}a"
  tags              = { Name = "jiwongak-test" }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }
  tags = { Name = "jiwongak-test" }
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

resource "aws_security_group" "api" {
  name        = "jiwongak-test"
  description = "jiwongak test server: HTTP/HTTPS, SSH from one IP"
  vpc_id      = aws_vpc.main.id

  dynamic "ingress" {
    for_each = { 22 = var.ssh_cidr, 80 = "0.0.0.0/0", 443 = "0.0.0.0/0" }
    content {
      protocol    = "tcp"
      from_port   = tonumber(ingress.key)
      to_port     = tonumber(ingress.key)
      cidr_blocks = [ingress.value]
    }
  }

  egress {
    protocol    = "-1"
    from_port   = 0
    to_port     = 0
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_key_pair" "deploy" {
  key_name   = "jiwongak-test"
  public_key = trimspace(file(pathexpand(var.ssh_public_key_path)))
}

resource "aws_instance" "api" {
  ami                                  = data.aws_ami.ubuntu.id
  instance_type                        = var.instance_type
  subnet_id                            = aws_subnet.public.id
  vpc_security_group_ids               = [aws_security_group.api.id]
  key_name                             = aws_key_pair.deploy.key_name
  associate_public_ip_address          = true # 고정 IP가 붙기 전에도 첫 설치(apt)가 되게 한다
  instance_initiated_shutdown_behavior = "stop"
  user_data                            = replace(file("${path.module}/cloud-init.yaml"), "\r\n", "\n")

  credit_specification {
    cpu_credits = var.cpu_credits
  }

  metadata_options {
    http_tokens                 = "required" # IMDSv2만
    http_put_response_hop_limit = 1          # 컨테이너에서 쓰지 않는다
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = var.root_volume_gb
    encrypted   = true
  }

  tags        = { Name = "jiwongak-test" }
  volume_tags = { Name = "jiwongak-test", Project = "jiwongak-test" }

  lifecycle {
    # 꺼진 동안 공인 IP가 사라지거나 새 AMI가 나와도 서버를 다시 만들지 않는다
    ignore_changes = [ami, user_data, associate_public_ip_address]
  }
}

# 껐다 켜도 주소(sslip.io 도메인·인증서·Vercel 설정)가 그대로이게 고정 IP를 쓴다
resource "aws_eip" "api" {
  domain = "vpc"
  tags   = { Name = "jiwongak-test" }
}

resource "aws_eip_association" "api" {
  instance_id   = aws_instance.api.id
  allocation_id = aws_eip.api.id
}

# ---------------------------------------------------------------- 자동 켜기·끄기(EventBridge Scheduler)
# 이 서버 한 대를 켜고 끄는 권한만 가진 역할
resource "aws_iam_role" "scheduler" {
  name = "jiwongak-test-scheduler"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "scheduler.amazonaws.com" }
      Action    = "sts:AssumeRole"
      Condition = { StringEquals = { "aws:SourceAccount" = data.aws_caller_identity.me.account_id } }
    }]
  })
}

resource "aws_iam_role_policy" "scheduler" {
  name = "start-stop-test-server"
  role = aws_iam_role.scheduler.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["ec2:StartInstances", "ec2:StopInstances"]
      Resource = aws_instance.api.arn
    }]
  })
}

resource "aws_scheduler_schedule" "power" {
  for_each = {
    start = { cron = var.start_cron, on = var.auto_start }
    stop  = { cron = var.stop_cron, on = var.auto_stop }
  }

  name                         = "jiwongak-test-${each.key}"
  state                        = each.value.on ? "ENABLED" : "DISABLED"
  schedule_expression          = each.value.cron
  schedule_expression_timezone = "Asia/Seoul"

  flexible_time_window {
    mode = "OFF"
  }

  target {
    arn      = "arn:aws:scheduler:::aws-sdk:ec2:${each.key}Instances"
    role_arn = aws_iam_role.scheduler.arn
    input    = jsonencode({ InstanceIds = [aws_instance.api.id] })
    retry_policy {
      maximum_event_age_in_seconds = 1800
      maximum_retry_attempts       = 5
    }
  }
}
