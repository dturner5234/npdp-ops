#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
TF_ROOT="$REPO_ROOT/terraform/environments"

load_env_file() {
  local env_file="$1"
  if [ ! -f "$env_file" ]; then
    return
  fi

  set -a
  # shellcheck disable=SC1090
  source "$env_file"
  set +a
}

load_env_file "$REPO_ROOT/.env"

ENVIRONMENT="${1:-${APP_ENV:-sandbox}}"
AWS_CONFIG_FILE_OVERRIDE=""

environment_config_file() {
  printf '%s/%s/config.json\n' "$TF_ROOT" "$ENVIRONMENT"
}

environment_config_value() {
  local jq_filter="$1"
  jq -r "$jq_filter" "$(environment_config_file)"
}

terraform_environment_dir() {
  local module_name="$1"
  printf '%s/%s/%s\n' "$TF_ROOT" "$ENVIRONMENT" "$module_name"
}

environment_account_id() {
  aws_cli sts get-caller-identity --query Account --output text
}

terraform_state_bucket_name() {
  local project env region account_id
  project="$(environment_config_value '.project')"
  env="$(environment_config_value '.env')"
  region="$(environment_config_value '.region')"
  account_id="$(environment_account_id)"

  printf '%s-%s-terraform-state-%s-%s\n' "$project" "$env" "$account_id" "$region" | tr '[:upper:]' '[:lower:]'
}

terraform_lock_table_name() {
  local project env
  project="$(environment_config_value '.project')"
  env="$(environment_config_value '.env')"

  printf '%s-%s-terraform-locks\n' "$project" "$env"
}

require_terraform_environment_dir() {
  local module_name="$1"
  local module_dir
  module_dir="$(terraform_environment_dir "$module_name")"

  if [ ! -d "$module_dir" ]; then
    echo "Terraform environment directory not found: $module_dir" >&2
    exit 1
  fi
}

phase_banner() {
  local message="$1"
  printf '\n==> %s\n' "$message"
}

require_command() {
  local command_name="$1"
  if command -v "$command_name" >/dev/null 2>&1; then
    return
  fi

  echo "Required command not found on PATH: ${command_name}" >&2
  exit 1
}

aws_cli() {
  if command -v aws >/dev/null 2>&1; then
    aws "$@"
    return
  fi

  python3 -m awscli "$@"
}

ensure_aws_cli_config() {
  if aws_cli sts get-caller-identity --query Account --output text >/dev/null 2>&1; then
    return
  fi

  AWS_CONFIG_FILE_OVERRIDE="$(mktemp)"
  printf '[default]\nregion = %s\n' "$(environment_config_value '.region')" > "$AWS_CONFIG_FILE_OVERRIDE"
  export AWS_CONFIG_FILE="$AWS_CONFIG_FILE_OVERRIDE"
}

terraform_output_raw() {
  local module_name="$1"
  local output_name="$2"
  require_terraform_environment_dir "$module_name"
  terraform -chdir="$(terraform_environment_dir "$module_name")" output -raw "$output_name"
}
