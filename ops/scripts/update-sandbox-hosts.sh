#!/usr/bin/env bash

if [ -z "${BASH_VERSION:-}" ]; then
  echo "This script must be run with bash, not sh." >&2
  echo "Use: ./ops/scripts/update-sandbox-hosts.sh sandbox" >&2
  exit 1
fi

set -euo pipefail

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh" "${1:-sandbox}"

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
shared_script_path="${script_dir}/update-sandbox-hosts-shared.sh"

print_only="${PRINT_ONLY:-false}"

if [ "${2:-}" = "--print-only" ]; then
  print_only="true"
fi

require_command aws
require_command jq
require_command python3

application_hostname="$(environment_config_value '.domain.application_hostname')"
project_name="$(environment_config_value '.project')"
environment_name="$(environment_config_value '.env')"
load_balancer_name="${project_name}-${environment_name}-alb"
hosts_block_name="app-hosts-${project_name}-${environment_name}"

read_platform_output() {
  local output_name="$1"
  local output_json

  if ! output_json="$(terraform -chdir="$(terraform_environment_dir "platform")" output -json 2>/dev/null)"; then
    return 1
  fi

  printf '%s' "$output_json" | jq -r --arg output_name "$output_name" '
    if has($output_name) then .[$output_name].value else empty end
  '
}

load_balancer_domain_name() {
  local domain_name=""

  if [ -d "$(terraform_environment_dir "platform")" ]; then
    domain_name="$(read_platform_output "alb_dns_name" || true)"
  fi

  if [ -n "$domain_name" ] && [ "$domain_name" != "null" ]; then
    printf '%s\n' "$domain_name"
    return
  fi

  ensure_aws_cli_config
  aws elbv2 describe-load-balancers \
    --names "$load_balancer_name" \
    --query 'LoadBalancers[0].DNSName' \
    --output text
}

resolve_ipv4_addresses() {
  local domain_name="$1"

  python3 - "$domain_name" <<'PY'
import socket
import sys

domain_name = sys.argv[1]
_, _, addresses = socket.gethostbyname_ex(domain_name)

if not addresses:
    raise SystemExit(f"No IPv4 addresses resolved for {domain_name}")

for address in dict.fromkeys(addresses):
    print(address)
PY
}

phase_banner "Resolving $ENVIRONMENT load balancer address"

load_balancer_domain_name="$(load_balancer_domain_name)"

if ! printf '%s\n' "$load_balancer_domain_name" | grep -Eq '^[A-Za-z0-9.-]+$'; then
  echo "Could not resolve a valid load balancer DNS name." >&2
  echo "Checked Terraform platform outputs and the live AWS load balancer named ${load_balancer_name}." >&2
  exit 1
fi

load_balancer_addresses=()
while IFS= read -r resolved_address; do
  if [ -n "$resolved_address" ]; then
    load_balancer_addresses+=("$resolved_address")
  fi
done <<EOF
$(resolve_ipv4_addresses "$load_balancer_domain_name")
EOF

for load_balancer_address in "${load_balancer_addresses[@]}"; do
  echo "$application_hostname -> $load_balancer_address"
done

managed_host_lines=()
for load_balancer_address in "${load_balancer_addresses[@]}"; do
  managed_host_lines+=("$load_balancer_address $application_hostname")
done

phase_banner "Managed /etc/hosts lines"
for managed_host_line in "${managed_host_lines[@]}"; do
  echo "$managed_host_line"
done

phase_banner "Refreshing shareable hardcoded hosts updater"

python3 - "$shared_script_path" "$hosts_block_name" "$application_hostname" "$(IFS=,; printf '%s' "${load_balancer_addresses[*]}")" <<'PY'
from pathlib import Path
import sys

script_path = Path(sys.argv[1])
hosts_block_name = sys.argv[2]
application_hostname = sys.argv[3]
addresses = [address for address in sys.argv[4].split(",") if address]

lines = [
    "#!/usr/bin/env bash",
    "",
    'if [ -z "${BASH_VERSION:-}" ]; then',
    '  echo "This script must be run with bash, not sh." >&2',
    '  exit 1',
    "fi",
    "",
    "set -euo pipefail",
    "",
    'print_only="${PRINT_ONLY:-false}"',
    "",
    'if [ "${1:-}" = "--print-only" ]; then',
    '  print_only="true"',
    "fi",
    "",
    f'application_hostname="{application_hostname}"',
    f'hosts_block_name="{hosts_block_name}"',
    "load_balancer_addresses=(",
]

for address in addresses:
    lines.append(f'  "{address}"')

lines.extend([
    ")",
    "",
    'echo ""',
    'echo "==> Managed /etc/hosts lines"',
    'for load_balancer_address in "${load_balancer_addresses[@]}"; do',
    '  echo "${load_balancer_address} ${application_hostname}"',
    "done",
    "",
    'if [ "$print_only" = "true" ]; then',
    '  echo ""',
    '  echo "==> Print-only mode enabled; not updating /etc/hosts"',
    '  exit 0',
    "fi",
    "",
    'echo ""',
    'echo "==> Updating /etc/hosts"',
    "",
    'temporary_hosts_file="$(mktemp)"',
    'python3 - "$temporary_hosts_file" "$(IFS=,; printf \'%s\' "${load_balancer_addresses[*]}")" "$hosts_block_name" "$application_hostname" <<\'INNER_PY\'',
    "from pathlib import Path",
    "import sys",
    "",
    "output_path = Path(sys.argv[1])",
    "addresses = [address for address in sys.argv[2].split(\",\") if address]",
    "hosts_block_name = sys.argv[3]",
    "application_hostname = sys.argv[4]",
    'hosts_path = Path("/etc/hosts")',
    'begin_marker = f"# BEGIN {hosts_block_name}"',
    'end_marker = f"# END {hosts_block_name}"',
    "",
    "managed_lines = [begin_marker]",
    "for address in addresses:",
    '    managed_lines.append(f"{address} {application_hostname}")',
    "managed_lines.append(end_marker)",
    'managed_block = "\\n".join(managed_lines)',
    "",
    "existing_text = hosts_path.read_text()",
    "start_index = existing_text.find(begin_marker)",
    "end_index = existing_text.find(end_marker)",
    "",
    "if start_index != -1 and end_index != -1 and end_index > start_index:",
    "    end_index += len(end_marker)",
    "    updated_text = existing_text[:start_index].rstrip()",
    "    if updated_text:",
    '        updated_text += "\\n\\n"',
    "    updated_text += managed_block",
    '    trailing_text = existing_text[end_index:].lstrip("\\n")',
    "    if trailing_text:",
    '        updated_text += "\\n\\n" + trailing_text',
    '    updated_text += "\\n"',
    "else:",
    "    updated_text = existing_text.rstrip()",
    "    if updated_text:",
    '        updated_text += "\\n\\n"',
    '    updated_text += managed_block + "\\n"',
    "",
    "lines = []",
    "inside_managed_block = False",
    "for line in updated_text.splitlines():",
    "    stripped = line.strip()",
    "",
    "    if stripped == begin_marker:",
    "        inside_managed_block = True",
    "        lines.append(line)",
    "        continue",
    "",
    "    if stripped == end_marker:",
    "        inside_managed_block = False",
    "        lines.append(line)",
    "        continue",
    "",
    "    if (",
    "        not inside_managed_block",
    "        and stripped",
    '        and not stripped.startswith("#")',
    "        and application_hostname in stripped",
    "    ):",
    "        continue",
    "",
    "    lines.append(line)",
    "",
    'updated_text = "\\n".join(lines).rstrip() + "\\n"',
    "",
    "output_path.write_text(updated_text)",
    "INNER_PY",
    "",
    'sudo cp "$temporary_hosts_file" /etc/hosts',
    'rm -f "$temporary_hosts_file"',
    "",
    'echo ""',
    'echo "==> Updated /etc/hosts entries for ${application_hostname}"',
    "",
])

script_path.write_text("\n".join(lines))
script_path.chmod(0o755)
PY

echo "$shared_script_path"

if [ "$print_only" = "true" ]; then
  phase_banner "Print-only mode enabled; not updating /etc/hosts"
  exit 0
fi

phase_banner "Updating /etc/hosts"

temporary_hosts_file="$(mktemp)"
python3 - "$temporary_hosts_file" "$(IFS=,; printf '%s' "${load_balancer_addresses[*]}")" "$hosts_block_name" "$application_hostname" <<'PY'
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
PY

sudo cp "$temporary_hosts_file" /etc/hosts
rm -f "$temporary_hosts_file"

phase_banner "Updated /etc/hosts entries for ${application_hostname}"
