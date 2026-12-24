output "public_ip" {
  value = aws_eip.api.public_ip
}

output "api_domain" {
  value = "${replace(aws_eip.api.public_ip, ".", "-")}.sslip.io"
}

output "instance_id" {
  value = aws_instance.api.id
}
