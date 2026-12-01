#!/usr/bin/env sh
# Download a pinned Terraform release into a local tools dir and verify SHA-256.
set -eu
version="${1:?version}"; dest="${2:?dest dir}"
os=$(uname -s | tr '[:upper:]' '[:lower:]')
arch=$(uname -m); [ "$arch" = x86_64 ] && arch=amd64; [ "$arch" = aarch64 ] && arch=arm64
zip="terraform_${version}_${os}_${arch}.zip"
sums="terraform_${version}_SHA256SUMS"
base="https://releases.hashicorp.com/terraform/${version}"
mkdir -p "$dest/dl"
cd "$dest/dl"
[ -f "$zip" ]  || curl --fail --location --silent --show-error -o "$zip" "$base/$zip"
[ -f "$sums" ] || curl --fail --location --silent --show-error -o "$sums" "$base/$sums"
grep " $zip\$" "$sums" | shasum -a 256 --check
unzip -o -q "$zip" terraform -d "$dest"
chmod +x "$dest/terraform"
"$dest/terraform" version | head -n1
