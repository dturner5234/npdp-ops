variable "project" {
  type = string
}

variable "env" {
  type = string
}

variable "region" {
  type = string
}

variable "tags" {
  type = map(string)
}

variable "network" {
  type = object({
    vpc_id                                             = string
    private_subnet_ids                                 = list(string)
    existing_secretsmanager_endpoint_security_group_id = string
  })
}
