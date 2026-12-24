variable "oci_profile" {
  description = "oci session authenticate로 만든 프로필 이름"
  type        = string
  default     = "jiwongak"
}

variable "region" {
  description = "계정의 홈 리전(무료 자원은 홈 리전에서만 만들 수 있다). 예: ap-osaka-1"
  type        = string
  validation {
    condition     = var.region != "ap-chuncheon-1"
    error_message = "춘천 리전에는 무료 A1 서버가 없습니다(오라클 문서, 2026-12-23 확인)."
  }
}

variable "compartment_ocid" {
  description = "자원을 둘 컴파트먼트(루트면 테넌시 OCID)"
  type        = string
}

variable "ssh_cidr" {
  description = "SSH를 허용할 주소. 이 PC의 공인 IP/32"
  type        = string
  validation {
    condition     = can(cidrhost(var.ssh_cidr, 0)) && var.ssh_cidr != "0.0.0.0/0"
    error_message = "SSH는 특정 주소(예: 203.0.113.5/32)에만 엽니다."
  }
}

variable "ssh_public_key_path" {
  type    = string
  default = "~/.ssh/jiwongak_oci.pub"
}

variable "ad_index" {
  description = "가용 도메인 번호. 자리가 없으면 있는 만큼 1, 2로 바꿔 본다"
  type        = number
  default     = 0
}

# 아래 상한은 상시 무료 한도다. 넘기면 요금이 붙거나 서버가 꺼질 수 있어 막아 둔다
variable "ocpus" {
  type    = number
  default = 2
  validation {
    condition     = var.ocpus >= 1 && var.ocpus <= 2
    error_message = "무료 한도는 2 OCPU입니다."
  }
}

variable "memory_gb" {
  type    = number
  default = 12
  validation {
    condition     = var.memory_gb >= 6 && var.memory_gb <= 12
    error_message = "무료 한도는 12GB이고, API와 임베딩 서버에 6GB 이상이 필요합니다."
  }
}

variable "boot_volume_gb" {
  type    = number
  default = 50
  validation {
    condition     = var.boot_volume_gb >= 50 && var.boot_volume_gb <= 200
    error_message = "50~200GB(무료 한도는 볼륨을 모두 합쳐 200GB)."
  }
}

variable "oci_auth" {
  description = "SecurityToken(로그인 토큰, 최대 약 8시간) 또는 ApiKey(만료 없음, 오래 기다릴 때만)"
  type        = string
  default     = "SecurityToken"

  validation {
    condition     = contains(["SecurityToken", "ApiKey"], var.oci_auth)
    error_message = "SecurityToken 또는 ApiKey만 쓸 수 있다."
  }
}
