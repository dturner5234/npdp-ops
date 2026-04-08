variable "project" {
  type = string
}

variable "env" {
  type = string
}

variable "tags" {
  type = map(string)
}

variable "network" {
  type = object({
    vpc_id             = string
    public_subnet_ids  = list(string)
    private_subnet_ids = list(string)
    alb_internal       = bool
  })
}

variable "domain" {
  type = object({
    zone_name            = string
    application_hostname = string
    create_private_zone  = bool
  })
}

variable "tls" {
  type = object({
    enable_https                = bool
    certificate_arn             = string
    create_private_certificates = bool
    private_zone_name           = string
    private_certificate_subject = object({
      common_name         = string
      organization        = string
      organizational_unit = string
      country             = string
      state               = string
      locality            = string
    })
  })
}
