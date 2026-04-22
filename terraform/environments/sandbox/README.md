# Sandbox Environment Wiring

The sandbox environment composition for NPDP services belongs here, but the
actual deployment wiring is intentionally ignored from git.

Tracked files in this directory are limited to templates and documentation.

The expected private local files in this directory include roots such as:

- `terraform-state/`
- `persistence/`
- `platform/`
- `import-host/`
- `import-services-foundation/`
- `import-services-deploy/`

These local roots should compose the modules from:

- `terraform/modules/shared`

The shared sandbox domain should stay unified, with path-based routing from the
shared load balancer. The current intended split is:

- `/fhir*`, `/docs*`, and `/openapi.json` -> FHIR API
- everything else -> another service such as the frontend later

The import host is a temporary sandbox-only helper for running the import
project close to Aurora without making the rest of the platform depend on a
larger always-on compute layer.

The import ECS rollout uses a two-step service split:

1. `import-services-foundation`
2. `import-services-deploy`

Apply the foundation root first so the deploy root can consume its remote
state outputs. Between those two applies, publish the writer and worker images
to the ECR repositories that the foundation root creates. After the deploy
apply, verify that the ECS writer service is stabilizing and that the record
workers can start against internal writer discovery.

`config.example.json` also shows the optional autoscaling shape for:

- the writer pool
- individual worker services

If you omit those `autoscaling` blocks in your local sandbox config, the import
services root will keep using the static `desired_count` values instead.

Use `config.example.json` as the starting point for local sandbox wiring.
