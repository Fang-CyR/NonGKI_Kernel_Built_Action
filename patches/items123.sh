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
# CVE-2024-46740 offsets overwrite UAF; hang unregistered readers;
# mmput/do_exit race; shrinker UAF; invalid inc weak removal
for h in 5a32bfd23022 46f1dea17b0e 252a2a5569eb a53e15e592b4 9d053f985613; do apply_stable $h; sleep 2; done
# 68a28f551e46 offset alignment, adapted (context differs on 4.14)
python3 - <<'PY'
import re,sys
p='drivers/android/binder.c'; s=open(p).read()
if 'object_offset % sizeof(void *)' in s: print('alignment already present'); sys.exit(0)
pat=re.compile(r'(if \(object_offset > tr->data_size - sizeof\(\*bp\)\)\s*\n\s*return ERR_PTR\(-EINVAL\);)')
m=pat.search(s)
assert m, 'binder_get_object bounds check not found'
add=m.group(1)+'\n\tif (!IS_ALIGNED(object_offset, sizeof(void *)))\n\t\treturn ERR_PTR(-EINVAL);'
s=s[:m.start()]+add+s[m.end():]
open(p,'w').write(s); print('alignment check added')
PY
grep -n 'IS_ALIGNED(object_offset' drivers/android/binder.c
git diff --stat -- drivers/android/ || true
echo '=== binder stage done ==='
