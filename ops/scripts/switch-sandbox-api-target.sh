#!/usr/bin/env bash

if [ -z "${BASH_VERSION:-}" ]; then
  echo "This script must be run with bash, not sh." >&2
  exit 1
fi

set -euo pipefail

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh" "${2:-sandbox}"

require_command aws
require_command jq

target_name="${1:-}"
print_only="${PRINT_ONLY:-false}"

if [ "${3:-}" = "--print-only" ] || [ "${2:-}" = "--print-only" ]; then
  print_only="true"
fi

case "$target_name" in
  fhir-api)
    target_group_name="npdp-sandbox-fhir-api"
    ;;
  fhir-gateway)
    target_group_name="npdp-sandbox-fhir-gateway"
    ;;
  *)
    echo "Usage: ./ops/scripts/switch-sandbox-api-target.sh <fhir-api|fhir-gateway> [sandbox] [--print-only]" >&2
    exit 1
    ;;
esac

ensure_aws_cli_config

project_name="$(environment_config_value '.project')"
environment_name="$(environment_config_value '.env')"
load_balancer_name="${project_name}-${environment_name}-alb"

phase_banner "Resolving sandbox ALB listener and shared FHIR rule"

https_listener_arn="$(aws elbv2 describe-listeners \
  --load-balancer-arn "$(aws elbv2 describe-load-balancers --names "$load_balancer_name" --query 'LoadBalancers[0].LoadBalancerArn' --output text)" \
  --query 'Listeners[?Port==`443`].ListenerArn | [0]' \
  --output text)"

if [ -z "$https_listener_arn" ] || [ "$https_listener_arn" = "None" ]; then
  echo "Could not resolve the HTTPS listener ARN for ${load_balancer_name}." >&2
  exit 1
fi

shared_rule_arn="$(
  aws elbv2 describe-rules --listener-arn "$https_listener_arn" --output json \
    | jq -r '
      .Rules[]
      | select(.Priority == "90")
      | .RuleArn
    ' \
    | head -n 1
)"

if [ -z "$shared_rule_arn" ] || [ "$shared_rule_arn" = "None" ]; then
  echo "Could not find the shared sandbox FHIR listener rule at priority 90." >&2
  exit 1
fi

target_group_arn="$(aws elbv2 describe-target-groups --names "$target_group_name" --query 'TargetGroups[0].TargetGroupArn' --output text)"

if [ -z "$target_group_arn" ] || [ "$target_group_arn" = "None" ]; then
  echo "Could not resolve target group ${target_group_name}." >&2
  exit 1
fi

current_target_group_arn="$(aws elbv2 describe-rules --rule-arns "$shared_rule_arn" --query 'Rules[0].Actions[0].TargetGroupArn' --output text)"

phase_banner "Current shared sandbox FHIR routing"
echo "Rule ARN: ${shared_rule_arn}"
echo "Current target group: ${current_target_group_arn}"
echo "Requested target group: ${target_group_arn}"

if [ "$print_only" = "true" ]; then
  phase_banner "Print-only mode enabled; not changing the ALB rule"
  exit 0
fi

if [ "$current_target_group_arn" = "$target_group_arn" ]; then
  phase_banner "Shared sandbox FHIR routing already points at ${target_group_name}"
  exit 0
fi

phase_banner "Switching shared sandbox FHIR routing to ${target_group_name}"

aws elbv2 modify-rule \
  --rule-arn "$shared_rule_arn" \
  --actions "Type=forward,TargetGroupArn=${target_group_arn}" \
  --output json >/dev/null

phase_banner "Updated shared sandbox FHIR routing"
echo "Now pointing to ${target_group_name}"
