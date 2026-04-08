# Sandbox Environment Wiring

The sandbox environment composition for NPDP services belongs here, but the
actual deployment wiring is intentionally ignored from git.

Tracked files in this directory are limited to templates and documentation.

The expected private local files in this directory include roots such as:

- `terraform-state/`
- `persistence/`
- `platform/`
- `import-host/`

These local roots should compose the modules from:

- `terraform/modules/shared`

The shared sandbox domain should stay unified, with path-based routing from the
shared load balancer. The current intended split is:

- `/fhir*`, `/docs*`, and `/openapi.json` -> FHIR API
- everything else -> another service such as the frontend later

The import host is a temporary sandbox-only helper for running the import
project close to Aurora without making the rest of the platform depend on a
larger always-on compute layer.

Use `config.example.json` as the starting point for local sandbox wiring.
