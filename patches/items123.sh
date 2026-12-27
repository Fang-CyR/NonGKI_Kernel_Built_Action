#!/bin/bash
# items123 stage 1a: binder post-EOL security backports
set -e
echo '=== items123 1a binder security ==='
apply_stable() {
  local h=$1; echo "--- stable $h"
  for i in 1 2 3 4 5; do curl -fsSL "https://git.kernel.org/pub/scm/linux/kernel/git/stable/linux.git/patch/?id=$h" -o /tmp/items123.patch && break; sleep 5; done
  grep -m1 '^Subject:' /tmp/items123.patch
  patch -p1 --forward --fuzz=3 < /tmp/items123.patch
}
# 5a32bfd23022 NOT fuzz-applied (wrong function in 4.14, build100).
# 68a28f551e46 alignment adaptation REMOVED: sizeof(void*) check in build102
# rejected valid 4-byte-aligned binder offsets, device stuck at MI logo.
for h in 46f1dea17b0e 252a2a5569eb a53e15e592b4 9d053f985613; do apply_stable $h; sleep 2; done
grep -n 'offset > buffer->data_size' drivers/android/binder.c | head
git diff --stat -- drivers/android/ || true
echo '=== binder stage done, base103 + MGLRU only (no 106 bundle) ==='
bash "$GITHUB_WORKSPACE/patches/mglru.sh"
