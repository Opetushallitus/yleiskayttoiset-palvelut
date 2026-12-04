#!/usr/bin/env bash
set -o errexit -o nounset -o pipefail

export CDK_DISABLE_CLI_TELEMETRY=true

function parse_env_from_script_name {
  local -r file_name="$(basename "$0")"
  if echo "${file_name}" | grep -E -q '.+-([^-]+)\.sh$'; then
    local -r env="$(echo "${file_name}" | sed -E -e 's|.+-([^-]+)\.sh$|\1|g')"
    info "Using env $env"
    echo $env
  else
    fatal "Don't call this script directly"
  fi
}

function require_docker {
  require_command docker
  docker ps >/dev/null 2>&1 || fatal "Running 'docker ps' failed. Is docker daemon running? Aborting."
}

function require_command {
  if ! command -v "$1" >/dev/null; then
    fatal "I require $1 but it's not installed. Aborting."
  fi
}

function init_nodejs {
  export NVM_DIR="${NVM_DIR:-$HOME/.cache/nvm}"
  set +o errexit
  source "$repo/scripts/nvm.sh"
  nvm use "${node_version}" || nvm install "${node_version}"
  set -o errexit
  corepack enable
}

function pnpm_ci_if_lockfile_has_changed {
  require_command shasum

  if [ ! -f "package.json" ]; then
    fatal "package.json is missing"
  elif [ ! -f "pnpm-lock.yaml" ]; then
    fatal "pnpm-lock.yaml is missing"
  elif [ ! -f "./node_modules/package.json.checksum" ]; then
    info "package.json checksum missing"
    pnpm install --frozen-lockfile
  elif [ ! -f "./node_modules/pnpm-lock.yaml.checksum" ]; then
    info "pnpm-lock.yaml checksum missing"
    pnpm install --frozen-lockfile
  elif ! shasum --check "./node_modules/package.json.checksum"; then
    info "package.json changed"
    pnpm install --frozen-lockfile
  elif ! shasum --check "./node_modules/pnpm-lock.yaml.checksum"; then
    info "pnpm-lock.yaml changed"
    pnpm install --frozen-lockfile
  else
    info "No changes in package.json or pnpm-lock.yaml"
  fi

  shasum pnpm-lock.yaml > "./node_modules/pnpm-lock.yaml.checksum"
  shasum package.json > "./node_modules/package.json.checksum"
}

function login_to_docker_if_possible {
  if [ -n "${DOCKER_USERNAME:-}" ] && [ -n "${DOCKER_PASSWORD:-}" ]; then
    info "Logging in to dockerhub"
    echo "${DOCKER_PASSWORD}" | docker login -u "${DOCKER_USERNAME}" --password-stdin
  else
    info "Not logging into dockerhub"
  fi
}

function fatal {
  log "ERROR" "$1"
  exit 1
}

function info {
  log "INFO" "$1"
}

function log {
  local -r level="$1"
  local -r message="$2"
  local -r timestamp=$(date +"%Y-%m-%d %H:%M:%S")

  echo >&2 -e "${timestamp} ${level} ${message}"
}

function aws {
  docker run \
    --platform linux/amd64 \
    --env AWS_PROFILE \
    --env AWS_DEFAULT_REGION \
    --env AWS_CONTAINER_CREDENTIALS_RELATIVE_URI \
    --volume "${HOME}/.aws:/root/.aws" \
    --volume "$(pwd):/aws" \
    --rm \
    --interactive \
    amazon/aws-cli:2.15.21 "$@"
}

function export_aws_credentials {
  local -r env=$1
  export AWS_PROFILE="oph-yleiskayttoiset-${env}"

  info "Checking AWS credentials for env ${env}"
  if ! aws sts get-caller-identity >/dev/null; then
    fatal "AWS credentials are not configured env $env. Aborting."
  fi
}
