#!/usr/bin/env bash

if [ -z "${BASH_VERSION:-}" ]; then
  echo "This script must be run with bash, not sh." >&2
  exit 1
fi

set -euo pipefail

print_only="${PRINT_ONLY:-false}"

if [ "${1:-}" = "--print-only" ]; then
  print_only="true"
fi

application_hostname="sandbox.npdp.cms.gov"
hosts_block_name="app-hosts-npdp-sandbox"
load_balancer_addresses=(
  "10.239.0.111"
  "10.239.0.45"
)

echo ""
echo "==> Managed /etc/hosts lines"
for load_balancer_address in "${load_balancer_addresses[@]}"; do
  echo "${load_balancer_address} ${application_hostname}"
done

if [ "$print_only" = "true" ]; then
  echo ""
  echo "==> Print-only mode enabled; not updating /etc/hosts"
  exit 0
fi

echo ""
echo "==> Updating /etc/hosts"

temporary_hosts_file="$(mktemp)"
python3 - "$temporary_hosts_file" "$(IFS=,; printf '%s' "${load_balancer_addresses[*]}")" "$hosts_block_name" "$application_hostname" <<'INNER_PY'
from pathlib import Path
import sys

output_path = Path(sys.argv[1])
addresses = [address for address in sys.argv[2].split(",") if address]
hosts_block_name = sys.argv[3]
application_hostname = sys.argv[4]
hosts_path = Path("/etc/hosts")
begin_marker = f"# BEGIN {hosts_block_name}"
end_marker = f"# END {hosts_block_name}"

managed_lines = [begin_marker]
for address in addresses:
    managed_lines.append(f"{address} {application_hostname}")
managed_lines.append(end_marker)
managed_block = "\n".join(managed_lines)

existing_text = hosts_path.read_text()
start_index = existing_text.find(begin_marker)
end_index = existing_text.find(end_marker)

if start_index != -1 and end_index != -1 and end_index > start_index:
    end_index += len(end_marker)
    updated_text = existing_text[:start_index].rstrip()
    if updated_text:
        updated_text += "\n\n"
    updated_text += managed_block
    trailing_text = existing_text[end_index:].lstrip("\n")
    if trailing_text:
        updated_text += "\n\n" + trailing_text
    updated_text += "\n"
else:
    updated_text = existing_text.rstrip()
    if updated_text:
        updated_text += "\n\n"
    updated_text += managed_block + "\n"

lines = []
inside_managed_block = False
for line in updated_text.splitlines():
    stripped = line.strip()

    if stripped == begin_marker:
        inside_managed_block = True
        lines.append(line)
        continue

    if stripped == end_marker:
        inside_managed_block = False
        lines.append(line)
        continue

    if (
        not inside_managed_block
        and stripped
        and not stripped.startswith("#")
        and application_hostname in stripped
    ):
        continue

    lines.append(line)

updated_text = "\n".join(lines).rstrip() + "\n"

output_path.write_text(updated_text)
INNER_PY

sudo cp "$temporary_hosts_file" /etc/hosts
rm -f "$temporary_hosts_file"

echo ""
echo "==> Updated /etc/hosts entries for ${application_hostname}"
