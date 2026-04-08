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
mapfile -t saved_values < <(load_warp_speed_state)

saved_import_host_id="${saved_values[0]}"
saved_import_host_type="${saved_values[1]}"
saved_aurora_writer_id="${saved_values[2]}"
saved_aurora_writer_class="${saved_values[3]}"

current_import_host_type="$(import_host_instance_type "$saved_import_host_id")"
current_import_host_state="$(import_host_instance_state "$saved_import_host_id")"
current_aurora_writer_class="$(aurora_instance_class "$saved_aurora_writer_id")"
current_aurora_status="$(aurora_instance_status "$saved_aurora_writer_id")"

phase_banner "Current warp speed state"
echo "Import host instance: ${saved_import_host_id}"
echo "Import host state: ${current_import_host_state}"
echo "Import host type: ${current_import_host_type}"
echo "Aurora writer instance: ${saved_aurora_writer_id}"
echo "Aurora writer status: ${current_aurora_status}"
echo "Aurora writer class: ${current_aurora_writer_class}"
echo "Restoring import host type: ${saved_import_host_type}"
echo "Restoring Aurora writer class: ${saved_aurora_writer_class}"

if [ "$print_only" = "true" ]; then
  phase_banner "Print-only mode enabled; not changing sizes"
  exit 0
fi

phase_banner "Restoring Aurora writer to ${saved_aurora_writer_class}"
if [ "$current_aurora_writer_class" != "$saved_aurora_writer_class" ]; then
  aws_cli rds modify-db-instance \
    --db-instance-identifier "$saved_aurora_writer_id" \
    --db-instance-class "$saved_aurora_writer_class" \
    --apply-immediately \
    --output json >/dev/null
  aws_cli rds wait db-instance-available --db-instance-identifier "$saved_aurora_writer_id"
else
  echo "Aurora writer is already at ${saved_aurora_writer_class}"
fi

phase_banner "Restoring import host to ${saved_import_host_type}"
if [ "$current_import_host_state" != "stopped" ]; then
  aws_cli ec2 stop-instances --instance-ids "$saved_import_host_id" --output json >/dev/null
  aws_cli ec2 wait instance-stopped --instance-ids "$saved_import_host_id"
fi

if [ "$current_import_host_type" != "$saved_import_host_type" ]; then
  aws_cli ec2 modify-instance-attribute \
    --instance-id "$saved_import_host_id" \
    --instance-type "$(printf '{"Value":"%s"}' "$saved_import_host_type")" \
    --output json >/dev/null
else
  echo "Import host is already at ${saved_import_host_type}"
fi

aws_cli ec2 start-instances --instance-ids "$saved_import_host_id" --output json >/dev/null
aws_cli ec2 wait instance-running --instance-ids "$saved_import_host_id"
aws_cli ec2 wait instance-status-ok --instance-ids "$saved_import_host_id"

rm -f "$state_file"

phase_banner "Warp speed disabled"
echo "Import host ${saved_import_host_id} restored to ${saved_import_host_type}"
echo "Aurora writer ${saved_aurora_writer_id} restored to ${saved_aurora_writer_class}"
