# Edge Module

This module owns the shared edge resources for the sandbox platform.

Managed resources:

- application load balancer
- security group
- shared listeners
- optional private Route 53 zone and shared application alias record
- optional private certificate resources

It intentionally does not own any service-specific target groups or routing
rules. Those belong in the service foundation modules so the shared domain can
forward by path.
