# Sandbox State Migration

This note tracks the live sandbox Terraform state split from the old
service-owned layout into the new shared `npdp-ops` layout.

## Current Remote State Keys

The live sandbox state bucket currently contains:

- `persistence/terraform.tfstate`
- `foundation/terraform.tfstate`
- `gateway-foundation/terraform.tfstate`

The new shared `platform` root in `npdp-ops` is initialized against:

- `platform/terraform.tfstate`

That key is currently empty, which is the correct starting point for a
controlled migration.

## Shared Roots

The target shared roots are:

1. `terraform-state`
2. `persistence`
3. `platform`

## Service Roots

Each service should then own:

1. `foundation`
2. `deploy`

## Proven Clean State Reuse

The new `persistence` root in `npdp-ops` can already read the live sandbox
remote state. The following addresses are present there:

- `module.database.aws_db_subnet_group.this`
- `module.database.aws_rds_cluster.this`
- `module.database.aws_rds_cluster_instance.this[0]`
- `module.database.aws_rds_cluster_parameter_group.this`
- `module.database.aws_secretsmanager_secret.database`
- `module.database.aws_secretsmanager_secret_version.database`
- `module.database.aws_security_group.database`
- `module.database.aws_vpc_security_group_egress_rule.database_all`
- `module.database.aws_vpc_security_group_ingress_rule.database_from_allowed_cidrs[...]`
- `module.database.random_password.master_password`

That means `persistence` is the cleanest shared layer and should be treated as
the first fully reused root.

## Old Foundation Split

The existing live `foundation/terraform.tfstate` mixes shared platform
resources with FHIR API service-specific resources.

### Move into shared `platform`

- `module.edge.aws_acm_certificate.private_edge`
- `module.edge.aws_acmpca_certificate.private_edge_root`
- `module.edge.aws_acmpca_certificate_authority.private_edge`
- `module.edge.aws_acmpca_certificate_authority_certificate.private_edge_root`
- `module.edge.aws_lb.this`
- `module.edge.aws_lb_listener.http`
- `module.edge.aws_lb_listener.https`
- `module.edge.aws_route53_zone.private_edge`
- `module.edge.aws_security_group.alb`
- `module.edge.aws_vpc_security_group_egress_rule.all`
- `module.edge.aws_vpc_security_group_ingress_rule.http`
- `module.edge.aws_vpc_security_group_ingress_rule.https`
- `module.platform.aws_cloudwatch_log_group.api`
- `module.platform.aws_ecs_cluster.this`
- `module.platform.aws_security_group.interface_endpoints`
- `module.platform.aws_vpc_endpoint.ecr_api`
- `module.platform.aws_vpc_endpoint.ecr_dkr`
- `module.platform.aws_vpc_endpoint.logs`
- `module.platform.aws_vpc_security_group_egress_rule.interface_endpoints_all`
- `module.platform.aws_vpc_security_group_ingress_rule.interface_endpoints_https`
- `module.platform.aws_vpc_security_group_ingress_rule.shared_secretsmanager_https`

Notes:

- `module.edge.aws_partition.current`
- `module.platform.aws_vpc.this`

are data sources and do not represent long-lived infrastructure ownership.

### Move into FHIR API `foundation`

- `module.platform.aws_ecr_repository.api`
- `module.edge.aws_lb_target_group.api`
- `module.edge.aws_lb_listener_rule.api_hostname`

These are service-specific resources in the new model.

### Retire or replace during the shared-domain move

- `module.edge.aws_route53_record.api_alias`

This record reflects the old dedicated hostname model
(`fhir.sandbox.npdp.cms.gov`). It should not be migrated blindly into the new
shared platform because the current direction is one shared application domain
with path-based routing.

## Gateway State

The existing `gateway-foundation/terraform.tfstate` currently contains:

- `module.gateway_foundation.aws_ecr_repository.gateway`
- `module.gateway_foundation.aws_lb_listener_rule.gateway_hostname`
- `module.gateway_foundation.aws_lb_target_group.gateway`
- `module.gateway_foundation.aws_route53_record.gateway_alias`
- `module.gateway_foundation.aws_secretsmanager_secret.oauth`
- `module.gateway_foundation.aws_secretsmanager_secret_version.oauth`

That state should be split the same way:

- repository, target group, listener rule, and secret stay with gateway
  `foundation`
- the dedicated gateway alias should be retired or replaced for the shared
  sandbox domain path-routing model

## Recommended Next Steps

1. Treat `persistence` as the first fully shared root.
2. Move the shared ALB, listener, certificate, DNS zone, cluster, log group,
   and endpoint resources from the old `foundation` state into the new
   `platform` state.
3. Move the FHIR API repository, target group, and listener rule into the new
   FHIR API `foundation` state.
4. Replace the old dedicated alias records with the shared domain routing
   model.
5. Repeat the same split for gateway `foundation`.
