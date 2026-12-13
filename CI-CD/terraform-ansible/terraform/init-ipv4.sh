#!/usr/bin/env bash
set -euo pipefail

# Download the pinned provider over IPv4 when Terraform's DNS lookup fails in WSL.
cd -- "$(dirname -- "${BASH_SOURCE[0]}")"

version=4.7.0
package="terraform-provider-docker_${version}_linux_amd64.zip"
checksums="terraform-provider-docker_${version}_SHA256SUMS"
release="https://github.com/kreuzwerker/terraform-provider-docker/releases/download/v${version}"
mirror_root="$PWD/.terraform/provider-mirror"
provider_directory="$mirror_root/registry.terraform.io/kreuzwerker/docker"

if [[ "$(uname -m)" != x86_64 ]]; then
  echo 'This helper is for Linux x86_64 only.' >&2
  exit 1
fi

mkdir -p -- "$provider_directory"

echo 'Downloading the Docker provider and published checksums over IPv4...'
curl -4 --fail --location --retry 2 --connect-timeout 15 --max-time 180 \
  --output "$provider_directory/$package" "$release/$package"
curl -4 --fail --location --retry 2 --connect-timeout 15 --max-time 60 \
  --output "$provider_directory/$checksums" "$release/$checksums"

echo 'Checking the downloaded archive against its published SHA-256 checksum...'
(
  cd -- "$provider_directory"
  expected=$(awk -v file="$package" '$2 == file || $2 == "*" file {print $1}' "$checksums")
  if [[ ! "$expected" =~ ^[[:xdigit:]]{64}$ ]]; then
    echo 'The published checksum for the provider archive was not found.' >&2
    exit 1
  fi
  printf '%s  %s\n' "$expected" "$package" | sha256sum --check --strict
)

echo 'Initialising Terraform from the verified local provider archive...'
terraform init -plugin-dir="$mirror_root"
