# Platform Module

This module owns the shared runtime infrastructure for NPDP services.

Managed resources:

- ECS cluster
- shared CloudWatch log group for ECS workloads
- VPC interface endpoint helpers used by private workloads

It intentionally does not own service-specific repositories, target groups, or
listener rules. Those belong in the service foundation modules.
