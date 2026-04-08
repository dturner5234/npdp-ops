#!/usr/bin/env bash

if [ -z "${BASH_VERSION:-}" ]; then
  echo "This script must be run with bash, not sh." >&2
  exit 1
fi

set -euo pipefail

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/warp-speed-common.sh" "${1:-sandbox}"

print_only="${PRINT_ONLY:-false}"

if [ "${1:-}" = "--print-only" ] || [ "${2:-}" = "--print-only" ]; then
  print_only="true"
fi

state_file="$(warp_speed_state_file)"
target_ec2_instance_type="$(warp_speed_target_ec2_instance_type)"
target_rds_instance_class="$(warp_speed_target_rds_instance_class)"
import_host_id="$(import_host_instance_id)"
aurora_writer_id="$(aurora_writer_instance_id)"
current_ec2_instance_type="$(import_host_instance_type "$import_host_id")"
current_ec2_state="$(import_host_instance_state "$import_host_id")"
current_rds_instance_class="$(aurora_instance_class "$aurora_writer_id")"
current_rds_status="$(aurora_instance_status "$aurora_writer_id")"

phase_banner "Current import host and Aurora writer sizes"
echo "Import host instance: ${import_host_id}"
echo "Import host state: ${current_ec2_state}"
echo "Import host type: ${current_ec2_instance_type}"
echo "Aurora writer instance: ${aurora_writer_id}"
echo "Aurora writer status: ${current_rds_status}"
echo "Aurora writer class: ${current_rds_instance_class}"
echo "Target import host type: ${target_ec2_instance_type}"
echo "Target Aurora writer class: ${target_rds_instance_class}"

if [ "$print_only" = "true" ]; then
  phase_banner "Print-only mode enabled; not changing sizes"
  exit 0
fi

if [ -f "$state_file" ]; then
  echo "Warp speed state file already exists: $state_file" >&2
  echo "Run warp-speed-off first if you want to return to the prior sizes." >&2
  exit 1
fi

phase_banner "Saving current sizes"
save_warp_speed_state
echo "Saved original sizes to $state_file"

phase_banner "Scaling Aurora writer to ${target_rds_instance_class}"
if [ "$current_rds_instance_class" != "$target_rds_instance_class" ]; then
  aws_cli rds modify-db-instance \
    --db-instance-identifier "$aurora_writer_id" \
    --db-instance-class "$target_rds_instance_class" \
    --apply-immediately \
    --output json >/dev/null
  aws_cli rds wait db-instance-available --db-instance-identifier "$aurora_writer_id"
else
  echo "Aurora writer is already at ${target_rds_instance_class}"
fi

phase_banner "Scaling import host to ${target_ec2_instance_type}"
if [ "$current_ec2_state" != "stopped" ]; then
  aws_cli ec2 stop-instances --instance-ids "$import_host_id" --output json >/dev/null
  aws_cli ec2 wait instance-stopped --instance-ids "$import_host_id"
fi

if [ "$current_ec2_instance_type" != "$target_ec2_instance_type" ]; then
  aws_cli ec2 modify-instance-attribute \
    --instance-id "$import_host_id" \
    --instance-type "$(printf '{"Value":"%s"}' "$target_ec2_instance_type")" \
    --output json >/dev/null
else
  echo "Import host is already at ${target_ec2_instance_type}"
fi

aws_cli ec2 start-instances --instance-ids "$import_host_id" --output json >/dev/null
aws_cli ec2 wait instance-running --instance-ids "$import_host_id"
aws_cli ec2 wait instance-status-ok --instance-ids "$import_host_id"

phase_banner "Warp speed enabled"
echo "Import host ${import_host_id} is now set to ${target_ec2_instance_type}"
echo "Aurora writer ${aurora_writer_id} is now set to ${target_rds_instance_class}"
