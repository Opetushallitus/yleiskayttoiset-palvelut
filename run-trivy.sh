#!/usr/bin/env bash
set -o errexit -o nounset -o pipefail
readonly repo="$(cd "$(dirname "$0")" && pwd)"
source "${repo}/scripts/lib/common-functions.sh"
readonly node_version=$(cat "$repo/.nvmrc")

function main {
  cd "$repo"
  init_nodejs
  pnpm_ci_if_lockfile_has_changed
  cd "$repo/docs"
  require_docker
  login_to_docker_if_possible
  pnpm exec ts-node holes.ts "${TRIVY_VIEW}"
  aws s3 cp --recursive ./trivy_reports s3://oph-yleiskayttoiset-trivy-results/trivy_reports
  aws s3 cp ./${TRIVY_VIEW}.html s3://oph-yleiskayttoiset-trivy-results/${TRIVY_VIEW}.html
}

main "$@"
