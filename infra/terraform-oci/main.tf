# 오라클 클라우드 상시 무료 자원만 만든다: VCN 1개, 공개 서브넷 1개, ARM A1 서버 1대(2 OCPU·12GB), 부트 볼륨.
# 순서는 docs/guides/RUNBOOK_오라클배포_v0.1.md. AWS 쪽(infra/terraform)과 상태 파일을 나눠 서로 건드리지 않는다.
terraform {
  required_version = ">= 1.6"
  required_providers {
    oci = { source = "oracle/oci", version = ">= 7.0" }
  }
}

provider "oci" {
  auth                = "SecurityToken" # oci session authenticate로 받은 짧은 토큰. API 키 파일을 두지 않는다
  config_file_profile = var.oci_profile
  region              = var.region
}

data "oci_identity_availability_domains" "all" {
  compartment_id = var.compartment_ocid
}

data "oci_core_images" "ubuntu" {
  compartment_id           = var.compartment_ocid
  operating_system         = "Canonical Ubuntu"
  operating_system_version = "24.04"
  shape                    = "VM.Standard.A1.Flex"
  sort_by                  = "TIMECREATED"
  sort_order               = "DESC"
}

resource "oci_core_vcn" "main" {
  compartment_id = var.compartment_ocid
  cidr_blocks    = ["10.20.0.0/16"]
  display_name   = "jiwongak-oci"
}

resource "oci_core_internet_gateway" "main" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.main.id
  display_name   = "jiwongak-oci"
}

resource "oci_core_route_table" "public" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.main.id
  display_name   = "jiwongak-oci-public"
  route_rules {
    destination       = "0.0.0.0/0"
    network_entity_id = oci_core_internet_gateway.main.id
  }
}

resource "oci_core_security_list" "api" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.main.id
  display_name   = "jiwongak-oci-api"

  egress_security_rules {
    destination = "0.0.0.0/0"
    protocol    = "all"
  }

  dynamic "ingress_security_rules" {
    for_each = { 22 = var.ssh_cidr, 80 = "0.0.0.0/0", 443 = "0.0.0.0/0" }
    content {
      protocol = "6" # TCP
      source   = ingress_security_rules.value
      tcp_options {
        min = tonumber(ingress_security_rules.key)
        max = tonumber(ingress_security_rules.key)
      }
    }
  }
}

resource "oci_core_subnet" "public" {
  compartment_id    = var.compartment_ocid
  vcn_id            = oci_core_vcn.main.id
  cidr_block        = "10.20.1.0/24"
  display_name      = "jiwongak-oci-public"
  route_table_id    = oci_core_route_table.public.id
  security_list_ids = [oci_core_security_list.api.id]
}

resource "oci_core_instance" "api" {
  compartment_id      = var.compartment_ocid
  availability_domain = data.oci_identity_availability_domains.all.availability_domains[var.ad_index].name
  display_name        = "jiwongak-oci-api"
  shape               = "VM.Standard.A1.Flex"

  shape_config {
    ocpus         = var.ocpus
    memory_in_gbs = var.memory_gb
  }

  source_details {
    source_type             = "image"
    source_id               = data.oci_core_images.ubuntu.images[0].id
    boot_volume_size_in_gbs = var.boot_volume_gb
  }

  create_vnic_details {
    subnet_id        = oci_core_subnet.public.id
    assign_public_ip = true
  }

  instance_options {
    are_legacy_imds_endpoints_disabled = true
  }

  metadata = {
    ssh_authorized_keys = trimspace(file(pathexpand(var.ssh_public_key_path)))
    user_data           = base64encode(replace(file("${path.module}/cloud-init.yaml"), "\r\n", "\n"))
  }

  lifecycle {
    ignore_changes = [source_details[0].source_id, metadata] # 새 Ubuntu 이미지가 나와도 서버를 다시 만들지 않는다
  }
}
