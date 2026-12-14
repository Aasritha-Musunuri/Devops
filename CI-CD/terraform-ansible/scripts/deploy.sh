#!/usr/bin/env bash
set -euo pipefail
umask 077

project_directory=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
state_directory="$HOME/devops-state/terraform-ansible"
image=${1:?Usage: bash scripts/deploy.sh ghcr.io/aasritha-musunuri/shipping-k8s:ta-COMMIT_SHA}

if [[ ! "$image" =~ ^ghcr\.io/aasritha-musunuri/shipping-k8s:ta-[0-9a-f]{40}$ ]]; then
  echo 'Expected the shipping image with a ta- prefix and full Git commit tag.' >&2
  exit 1
fi
if [[ ! -s "$state_directory/terraform.tfstate" || ! -d "$state_directory/provider-mirror" ]]; then
  echo 'Persistent state or provider mirror missing. Run scripts/prepare-state.sh from the original project first.' >&2
  exit 1
fi

exec 9>"$state_directory/deployment.lock"
flock -n 9 || { echo 'Another deployment is using this state directory.' >&2; exit 1; }

docker info >/dev/null
terraform -chdir="$project_directory/terraform" init -input=false -reconfigure \
  -lockfile=readonly -backend-config="path=$state_directory/terraform.tfstate" \
  -plugin-dir="$state_directory/provider-mirror"
terraform -chdir="$project_directory/terraform" validate

plan_file=$(mktemp "$state_directory/deploy.XXXXXX.tfplan")
trap 'rm -f -- "$plan_file"' EXIT
terraform -chdir="$project_directory/terraform" plan -input=false -lock-timeout=60s \
  -var="application_image=$image" -out="$plan_file"
terraform -chdir="$project_directory/terraform" apply -input=false "$plan_file"

# Reload Nginx after container replacement so it resolves the current upstream IP.
ansible-playbook -i "$project_directory/ansible/inventory.yml" \
  "$project_directory/ansible/configure.yml" -e force_nginx_reload=true

expected_image=$(docker image inspect "$image" --format '{{.Id}}')
running_image=$(docker inspect shipping-ansible-app --format '{{.Image}}')
if [[ "$running_image" != "$expected_image" ]]; then
  echo 'The running container does not match the requested image.' >&2
  exit 1
fi
echo "Verified deployment of $image through Nginx on port 8086."
