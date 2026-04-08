# Import Host Module

This module provisions a sandbox EC2 host for temporary import and writer work.

It is intentionally small and opinionated:

- installs Docker and basic helper tools
- uses Amazon Linux 2023
- starts in a private subnet by default
- supports SSM and optional SSH access
