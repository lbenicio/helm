#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
helm_version="v4.3.2"
helm_archive="helm-${helm_version}-linux-amd64.tar.gz"
helm_sha256="d1c0278d46beab79582d7e50f5b3dc206944ba8e577cde618513fd07daa53983"
build_dir="$(mktemp -d)"
trap 'rm -rf "$build_dir"' EXIT

if [[ "$(uname -s)" != "Linux" || "$(uname -m)" != "x86_64" ]]; then
	echo "Cloudflare asset build expects a Linux x86_64 builder." >&2
	exit 1
fi

curl --fail --location --silent --show-error \
	"https://get.helm.sh/${helm_archive}" \
	--output "${build_dir}/${helm_archive}"
printf '%s  %s\n' "$helm_sha256" "${build_dir}/${helm_archive}" | sha256sum --check --status
tar -xzf "${build_dir}/${helm_archive}" -C "$build_dir"

export PATH="${build_dir}/linux-amd64:${PATH}"
helm version --short
make -C "$repo_root" package
