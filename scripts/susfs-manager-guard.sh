#!/usr/bin/env bash
# 手动拉取 Root 管理器内核层（替代 curl setup.sh | bash 那条会静默落到 main 的路径）
# 用法: susfs-manager-guard.sh <owner/repo> <内置分支> <目标目录>
#   例: susfs-manager-guard.sh SukiSU-Nova/SukiSU-Nova builtin-new drivers/kernelsu
set -euo pipefail

REPO="${1:?repo}"
BRANCH="${2:?branch}"
DEST="${3:?dest}"

case "$REPO" in
  Baka-SU/BaKaSU) NEED_SUBMODULE=1 ;;
  *)              NEED_SUBMODULE=0 ;;
  esac

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

if [ "$BRANCH" = "latest-tag" ]; then
  TAG="$(git ls-remote --tags --refs "https://github.com/${REPO}.git" \
        | awk -F/ '{print $NF}' | sort -V | tail -1)"
  [ -n "$TAG" ] || { echo "::error title=取不到 tag::${REPO} 没有可用 tag"; exit 21; }
  echo "== 拉取 ${REPO} 最新 tag ${TAG} =="
  git clone --depth=1 --single-branch --branch "$TAG" "https://github.com/${REPO}.git" "$tmp/src" \
    || { echo "::error title=拉取失败::${REPO}@${TAG}"; exit 21; }
  BRANCH="$TAG"
else
  echo "== 拉取 ${REPO} 的 ${BRANCH} 分支（不回落、不猜分支）=="
  git clone --depth=1 --single-branch --branch "$BRANCH" "https://github.com/${REPO}.git" "$tmp/src" \
    || { echo "::error title=分支拉取失败::${REPO} 没有 ${BRANCH} 分支（不做 main 回落）"; exit 21; }
fi

actual="$(git -C "$tmp/src" rev-parse --abbrev-ref HEAD || echo unknown)"
if [ "$actual" != "$BRANCH" ]; then
  echo "::error title=分支不符::期望 ${BRANCH}，实际 ${actual}"
  exit 22
fi
echo "实际分支: ${actual}"
git -C "$tmp/src" log -1 --format='  commit: %h  %s  (%ci)' || true

KC="$tmp/src/kernel/Kconfig"
if [ ! -f "$KC" ]; then
  echo "::error title=结构异常::${REPO}@${BRANCH} 没有 kernel/Kconfig"
  exit 23
fi
if ! grep -qE '^[[:space:]]*config[[:space:]]+KSU_SUSFS' "$KC"; then
  echo "::error title=该分支没有 SUSFS 配置项::kernel/Kconfig 里找不到 config KSU_SUSFS"
  echo "— 该分支实际的 KSU 配置项："
  grep -nE '^[[:space:]]*config[[:space:]]+KSU' "$KC" | head -20 || true
  echo "— 结论：在这条分支上编，CONFIG_KSU_SUSFS 一定会被 olddefconfig 丢掉"
  exit 23
fi
echo "SUSFS 配置项存在:"
grep -nE '^[[:space:]]*config[[:space:]]+KSU_SUSFS' "$KC"

rm -rf "$DEST"
if [ "$NEED_SUBMODULE" = "1" ]; then
  echo "BaKaSU: 用 git submodule add（其 Kbuild 强制要求 submodule）"
  rm -rf "$DEST"
  git submodule add --force "https://github.com/${REPO}.git" "$DEST" 2>/dev/null || true
  if [ -d "$DEST/.git" ] || [ -f "$DEST/.git" ]; then
    git -C "$DEST" fetch --depth=1 origin "$BRANCH" --force || true
    git -C "$DEST" checkout --force FETCH_HEAD || { echo "::error title=submodule 切换失败::"; exit 24; }
  fi
else
  cp -a "$tmp/src" "$DEST"
  rm -rf "$DEST/.git"
fi

[ -f "$DEST/kernel/setup.sh" ] && echo "（setup.sh 未执行：克隆与分支由本步骤负责，避免其内部 cd 目录名不一致导致静默回落）"
echo "已落盘到 ${DEST}"
ls -1 "$DEST/kernel" 2>/dev/null | head -15 || true
