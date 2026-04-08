# NPDP Ops Terraform Implementation

## Intent

`npdp-ops` is the shared Terraform home for NPDP environment deployment.

This repository should own the infrastructure that is shared across services,
while each service plugs into that shared platform from its own repository.

## Target Layer Model

### Shared roots

These are expected to be composed per environment:

1. `terraform-state`
   - remote state bucket and lock table
2. `persistence`
   - shared Aurora and other stateful backing services
3. `platform`
   - shared ECS cluster, shared application load balancer, listeners, shared
     DNS, certificates, logging, and private endpoint patterns
4. `import-host`
   - temporary sandbox helper EC2 host for running import and writer work
   - kept small enough to resize up and down as needed

### Service roots

Each service should then have two Terraform steps in its own repository:

1. `foundation`
2. `deploy`

That split keeps the shared environment stable while making service deploys
fast and understandable.

## Routing Model

Sandbox should use one shared domain, not one hostname per service.

The shared application load balancer should terminate traffic for:

- `sandbox.npdp.cms.gov`

Then listener rules should forward by path. The current expected pattern is:

- `/fhir*` -> FHIR API
- `/docs*` -> FHIR API
- `/openapi.json` -> FHIR API
- everything else -> frontend or another service later

That keeps the browser and documentation surface on one domain while reducing
certificate and host-routing sprawl.

## Module Model

### Shared modules

Tracked under `terraform/modules/shared`:

- `terraform-state`
- `database`
- `platform`
- `edge`
- `import-host`

These should remain service-agnostic.

The import host is the one exception here in the sense that it is not service
agnostic in the same way as networking or persistence, but it still belongs in
`npdp-ops` because it supports the shared sandbox import workflow rather than a
single service repo.

## Migration Approach

This repository is being set up additively first.

That means:

1. centralize the shared modules here
2. keep the service roots in the service repositories
3. prove the `npdp-ops` shared environment composition path
4. keep service ownership out of `npdp-ops`

That reduces breakage while moving us toward the desired ownership boundary.
