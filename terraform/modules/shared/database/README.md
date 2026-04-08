# Database Module

This module owns the Aurora PostgreSQL layer for `npdp-fhir-api`.

Managed resources:

- Aurora PostgreSQL cluster
- cluster instances
- database subnet group
- cluster parameter group
- database security group
- one Secrets Manager secret containing the connection contract

The current scaffold keeps the same custom-managed secret pattern as `npdp-client`.
The implementation plan calls out managed credentials or explicit rotation as the next hardening pass.
