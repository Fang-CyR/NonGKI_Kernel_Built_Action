#!/bin/bash
# items123 stage 1a: binder post-EOL security backports (one subsystem at a time)
set -e
echo '=== items123 1a binder security ==='
apply_stable() {
  local h=$1; echo "--- stable $h"
  for i in 1 2 3 4 5; do curl -fsSL "https://git.kernel.org/pub/scm/linux/kernel/git/stable/linux.git/patch/?id=$h" -o /tmp/items123.patch && break; echo "curl retry $i"; sleep 10; done
  grep -m1 '^Subject:' /tmp/items123.patch
  patch -p1 --forward --fuzz=3 < /tmp/items123.patch
}
for h in 5a32bfd23022 46f1dea17b0e 252a2a5569eb a53e15e592b4 9d053f985613; do apply_stable $h; sleep 2; done
# 68a28f551e46 offset alignment, adapted: insert at binder_get_object entry
# (exact body anchor absent after CIP+freeze; signature is the stable anchor)
python3 - <<'PY'
import re,sys
p='drivers/android/binder.c'; s=open(p).read()
if 'IS_ALIGNED(offset, sizeof(void *))' in s: print('alignment already present'); sys.exit(0)
m=re.search(r'binder_get_object\s*\([^)]*\)\s*\{', s)
assert m, 'binder_get_object definition not found'
ins='\n\tif (!IS_ALIGNED(offset, sizeof(void *)))\n\t\treturn 0;'
s=s[:m.end()]+ins+s[m.end():]
open(p,'w').write(s); print('alignment check added at binder_get_object entry')
PY
grep -n -A2 'binder_get_object' drivers/android/binder.c | head -n 20
git diff --stat -- drivers/android/ || true
echo '=== binder stage done ==='
