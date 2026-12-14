#!/usr/bin/env bash
set -euo pipefail
umask 077

project_directory=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
state_directory="$HOME/devops-state/terraform-ansible"
source_state="$project_directory/terraform/terraform.tfstate"
source_mirror="$project_directory/terraform/.terraform/provider-mirror"

mkdir -p -- "$state_directory"
chmod 700 "$state_directory"
exec 9>"$state_directory/deployment.lock"
flock -n 9 || { echo 'Another deployment is using this state directory.' >&2; exit 1; }

if [[ -f "$state_directory/terraform.tfstate" ]]; then
  echo 'Persistent state already exists; it will not be overwritten.'
else
  python3 - "$source_state" <<'PY'
import json
import sys
with open(sys.argv[1], encoding='utf-8') as file:
    state = json.load(file)
resources = {(r['type'], r['name']) for r in state.get('resources', [])}
required = {('docker_network', 'shipping'), ('docker_container', 'web_host'),
            ('docker_container', 'application')}
if not required.issubset(resources):
    raise SystemExit('Existing state does not contain all expected shipping resources.')
PY
  install -m 600 "$source_state" "$state_directory/terraform.tfstate"
  install -m 600 "$source_state" "$state_directory/initial-state.backup"
  echo 'Copied the existing infrastructure state and an initial backup.'
fi

if [[ ! -d "$state_directory/provider-mirror" ]]; then
  if [[ ! -d "$source_mirror" ]]; then
    echo 'Local provider mirror not found. Run terraform/init-ipv4.sh first.' >&2
    exit 1
  fi
  cp -R -- "$source_mirror" "$state_directory/provider-mirror"
fi

echo "Persistent state directory: $state_directory"
echo 'State preparation complete. Use scripts/deploy.sh for future deployments.'
