variable "region" {
  type    = string
  default = "ap-northeast-2"
}

variable "ssh_cidr" {
  description = "SSH를 허용할 주소(이 PC의 공인 IP/32)"
  type        = string

  validation {
    condition     = can(cidrhost(var.ssh_cidr, 0)) && endswith(var.ssh_cidr, "/32")
    error_message = "주소 하나(/32)만 허용한다."
  }
}

variable "ssh_public_key_path" {
  type    = string
  default = "~/.ssh/jiwongak_test.pub"
}

variable "instance_type" {
  description = "운영과 같은 크기"
  type        = string
  default     = "t3.medium"
}

variable "cpu_credits" {
  description = "standard는 추가 요금이 없다. 이미지를 처음 만들 때만 unlimited로 두면 빠르다"
  type        = string
  default     = "standard"
}

variable "root_volume_gb" {
  type    = number
  default = 30
}

variable "auto_start" {
  description = "true면 start_cron에 자동으로 켠다. 기본은 필요한 날만 직접 켠다(사용자 결정 2026-12-24)"
  type        = bool
  default     = false
}

variable "auto_stop" {
  description = "true면 매일 stop_cron에 끈다. 켜 둔 것을 잊어도 요금이 쌓이지 않는다"
  type        = bool
  default     = true
}

variable "start_cron" {
  description = "켜는 시각(한국 시간). 평일만이면 cron(0 9 ? * MON-FRI *)"
  type        = string
  default     = "cron(0 9 * * ? *)"
}

variable "stop_cron" {
  description = "끄는 시각(한국 시간). 켜는 요일을 줄여도 매일 두는 편이 안전하다(손으로 켠 서버도 꺼진다)"
  type        = string
  default     = "cron(0 18 * * ? *)"
}
