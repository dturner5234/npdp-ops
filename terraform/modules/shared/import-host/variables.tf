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
    vpc_id             = string
    private_subnet_ids = list(string)
  })
}

variable "database_secret_arns" {
  type    = list(string)
  default = []
}

variable "import_host" {
  type = object({
    instance_type               = string
    root_volume_size_gib        = number
    associate_public_ip_address = bool
    key_name                    = optional(string, "")
    ssh_cidr_blocks             = optional(list(string), [])
    docker_data_directory       = optional(string, "/opt/npdp/import-workspace")
    host_name                   = optional(string, "")
  })
}
