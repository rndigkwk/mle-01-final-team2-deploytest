output "public_ip" {
  value = oci_core_instance.api.public_ip
}

output "api_domain" {
  description = "도메인 없이 쓰는 HTTPS 주소(운영 도메인을 건드리지 않는다)"
  value       = "${replace(oci_core_instance.api.public_ip, ".", "-")}.sslip.io"
}
