#!/usr/bin/env bash
set -Eeuo pipefail

if [[ "$(id -u)" -ne 0 ]]; then
    echo "Ejecuta este script con sudo." >&2
    exit 1
fi

. /etc/os-release
if [[ "$ID" != "ubuntu" || "$VERSION_ID" != "24.04" ]]; then
    echo "Se requiere Ubuntu 24.04; se detectó $PRETTY_NAME." >&2
    exit 1
fi

architecture="$(dpkg --print-architecture)"
if [[ "$architecture" != "amd64" && "$architecture" != "arm64" ]]; then
    echo "Arquitectura no soportada: $architecture." >&2
    exit 1
fi

script_dir="$(cd "$(dirname "$0")" && pwd)"
install_dir="/opt/vialtros-jenkins"

export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y ca-certificates curl gnupg

install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg \
    -o /etc/apt/keyrings/docker.asc
chmod a+r /etc/apt/keyrings/docker.asc

echo "deb [arch=$architecture signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $VERSION_CODENAME stable" \
    > /etc/apt/sources.list.d/docker.list

apt-get update
apt-get install -y docker-ce docker-ce-cli containerd.io \
    docker-buildx-plugin docker-compose-plugin
systemctl enable --now docker

install -d -m 0750 "$install_dir"
install -d -o 1000 -g 1000 -m 0750 /var/jenkins_home
install -m 0644 "$script_dir/Dockerfile" "$install_dir/Dockerfile"
install -m 0644 "$script_dir/compose.yaml" "$install_dir/compose.yaml"

docker_gid="$(getent group docker | cut -d: -f3)"
if [[ -z "$docker_gid" ]]; then
    echo "No se pudo detectar el GID del grupo docker." >&2
    exit 1
fi
printf 'DOCKER_GID=%s\n' "$docker_gid" > "$install_dir/.env"
chmod 0600 "$install_dir/.env"

docker compose \
    --env-file "$install_dir/.env" \
    --file "$install_dir/compose.yaml" \
    up --detach --build

docker compose \
    --env-file "$install_dir/.env" \
    --file "$install_dir/compose.yaml" \
    ps
