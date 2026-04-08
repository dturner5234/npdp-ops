output "instance_id" {
  value = aws_instance.this.id
}

output "instance_arn" {
  value = aws_instance.this.arn
}

output "private_ip" {
  value = aws_instance.this.private_ip
}

output "availability_zone" {
  value = aws_instance.this.availability_zone
}

output "security_group_id" {
  value = aws_security_group.this.id
}

output "instance_type" {
  value = aws_instance.this.instance_type
}

output "iam_instance_profile_name" {
  value = aws_iam_instance_profile.this.name
}
