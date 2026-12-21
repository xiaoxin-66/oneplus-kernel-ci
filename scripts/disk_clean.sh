#!/bin/bash
set -e
source "$(dirname "$0")/../lib/common.sh"

info "清理 GitHub Runner 冗余占用"

sudo apt-get remove -y --purge man-db ghc* google-cloud-sdk azure-cli dotnet* \
  >/dev/null 2>&1 || true
sudo apt-get autoremove -y >/dev/null 2>&1 || true
sudo apt-get clean >/dev/null 2>&1 || true

docker system prune -af >/dev/null 2>&1 || true
docker volume prune -f >/dev/null 2>&1 || true

sudo rm -rf /usr/share/swift /usr/share/miniconda /usr/share/az* \
  /opt/ghc /opt/hostedtoolcache/CodeQL /opt/hostedtoolcache/Python \
  /usr/local/lib/node_modules /usr/local/share/chromium \
  /usr/local/share/powershell /usr/local/lib/ruby \
  2>/dev/null || true

sudo rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/* 2>/dev/null || true

info "清理完成"
df -h / | tail -n1
