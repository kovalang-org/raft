#!/usr/bin/env bash
# Clone the ported upstream into upstream/ at the commit this port follows (read-only reference; ignored by git).
set -euo pipefail
cd "$(dirname "$0")/.."
commit=2acdff9d79e3
if [ ! -d upstream/etcd-raft/.git ]; then
  git clone -q --filter=blob:none https://github.com/etcd-io/raft upstream/etcd-raft
fi
git -C upstream/etcd-raft checkout -q "$commit"
git -C upstream/etcd-raft log -1 --format='upstream/etcd-raft at %h (%cs) %s'
