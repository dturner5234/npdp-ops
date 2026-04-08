# NPDP Ops Terraform

This repository owns shared NPDP deployment infrastructure.

The goal is to stop duplicating sandbox and future environment platform code
across service repositories like:

- `npdp-fhir-api`
- `npdp-fhir-gateway`

## Ownership Boundary

`npdp-ops` owns:

- remote Terraform state bootstrap
- shared persistence and database deployment
- shared network-aware platform resources
- shared ECS cluster and load balancer listeners
- shared DNS and certificates
- shared logging and private endpoint patterns
- temporary shared helper compute such as the sandbox import host

Service repositories own:

- service container images
- service runtime configuration shape
- service tests
- service-specific deployment inputs
- service `foundation` Terraform
- service `deploy` Terraform

## Layout

- `terraform/modules/shared`
  - `terraform-state`
  - `database`
  - `platform`
  - `edge`
  - `import-host`
- `terraform/environments`
  - local environment wiring and deployment values

Everything under `terraform/environments` is intentionally ignored from git
except tracked templates and documentation.

## Current Direction

`npdp-ops` now focuses only on shared infrastructure, persistence, and
platform routing. Service repositories own their own `foundation` and
`deploy` layers. Temporary sandbox helper compute, like the import host, also
lives here when it supports the shared environment.
