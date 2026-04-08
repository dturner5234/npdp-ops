#!/usr/bin/env bash
set -euo pipefail

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh" "${1:-sandbox}"

require_command jq
require_command python3

warp_speed_state_file() {
  printf '%s/npdp-warp-speed-state.json\n' "${TMPDIR:-/tmp}"
}

warp_speed_target_ec2_instance_type() {
  printf '%s\n' "${WARP_SPEED_EC2_INSTANCE_TYPE:-m6i.4xlarge}"
}

warp_speed_target_rds_instance_class() {
  printf '%s\n' "${WARP_SPEED_RDS_INSTANCE_CLASS:-db.r6g.4xlarge}"
}

import_host_instance_name() {
  environment_config_value '.import_host.host_name'
}

import_host_instance_id() {
  local instance_name
  instance_name="$(import_host_instance_name)"

  aws_cli ec2 describe-instances \
    --filters \
      "Name=tag:Name,Values=${instance_name}" \
      "Name=instance-state-name,Values=pending,running,stopping,stopped" \
    --query 'Reservations[0].Instances[0].InstanceId' \
    --output text
}

import_host_instance_type() {
  local instance_id
  instance_id="$1"

  aws_cli ec2 describe-instances \
    --instance-ids "$instance_id" \
    --query 'Reservations[0].Instances[0].InstanceType' \
    --output text
}

import_host_instance_state() {
  local instance_id
  instance_id="$1"

  aws_cli ec2 describe-instances \
    --instance-ids "$instance_id" \
    --query 'Reservations[0].Instances[0].State.Name' \
    --output text
}

aurora_cluster_identifier() {
  environment_config_value '.database.cluster_identifier'
}

aurora_writer_instance_id() {
  local cluster_identifier
  cluster_identifier="$(aurora_cluster_identifier)"

  aws_cli rds describe-db-clusters \
    --db-cluster-identifier "$cluster_identifier" \
    --query 'DBClusters[0].DBClusterMembers[?IsClusterWriter==`true`].DBInstanceIdentifier | [0]' \
    --output text
}

aurora_instance_class() {
  local db_instance_id
  db_instance_id="$1"

  aws_cli rds describe-db-instances \
    --db-instance-identifier "$db_instance_id" \
    --query 'DBInstances[0].DBInstanceClass' \
    --output text
}

aurora_instance_status() {
  local db_instance_id
  db_instance_id="$1"

  aws_cli rds describe-db-instances \
    --db-instance-identifier "$db_instance_id" \
    --query 'DBInstances[0].DBInstanceStatus' \
    --output text
}

save_warp_speed_state() {
  local state_file instance_id writer_instance_id instance_type db_instance_class
  state_file="$(warp_speed_state_file)"
  instance_id="$(import_host_instance_id)"
  writer_instance_id="$(aurora_writer_instance_id)"
  instance_type="$(import_host_instance_type "$instance_id")"
  db_instance_class="$(aurora_instance_class "$writer_instance_id")"

  python3 - "$state_file" "$instance_id" "$instance_type" "$writer_instance_id" "$db_instance_class" <<'PY'
import json
import sys
from pathlib import Path

state_file = Path(sys.argv[1])
state = {
    "import_host_instance_id": sys.argv[2],
    "import_host_instance_type": sys.argv[3],
    "aurora_writer_instance_id": sys.argv[4],
    "aurora_writer_instance_class": sys.argv[5],
}
state_file.write_text(json.dumps(state, indent=2, sort_keys=True) + "\n")
PY
}

load_warp_speed_state() {
  local state_file
  state_file="$(warp_speed_state_file)"

  if [ ! -f "$state_file" ]; then
    echo "Warp speed state file not found: $state_file" >&2
    echo "Run warp-speed-on first so the original sizes can be restored safely." >&2
    exit 1
  fi

  python3 - "$state_file" <<'PY'
import json
import sys
from pathlib import Path

state = json.loads(Path(sys.argv[1]).read_text())

for key in (
    "import_host_instance_id",
    "import_host_instance_type",
    "aurora_writer_instance_id",
    "aurora_writer_instance_class",
):
    if key not in state or not state[key]:
        raise SystemExit(f"Missing {key} in warp speed state file")

print(state["import_host_instance_id"])
print(state["import_host_instance_type"])
print(state["aurora_writer_instance_id"])
print(state["aurora_writer_instance_class"])
PY
}
