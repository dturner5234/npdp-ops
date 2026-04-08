variable "project" {
  type = string
}

variable "env" {
  type = string
}

variable "tags" {
  type = map(string)
}

variable "database" {
  type = object({
    cluster_identifier = string
    master_username    = string
    instance_class     = string
    instance_count     = number
    port               = number
    engine_version     = optional(string, "16.6")
    database_name      = optional(string, "hapi")
  })
}

variable "network" {
  type = object({
    vpc_id                       = string
    public_subnet_ids            = list(string)
    private_subnet_ids           = list(string)
    alb_internal                 = bool
    allowed_postgres_cidr_blocks = optional(list(string), [])
  })
}
