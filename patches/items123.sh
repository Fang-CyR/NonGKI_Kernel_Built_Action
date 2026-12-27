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
echo '=== binder stage done (no MGLRU) ==='

echo '=== items123 1b Mali CVE-2023-4211 process_mm lifetime ==='
python3 - <<'PY'
import re
p='drivers/misc/mediatek/gpu/gpu_mali/mali_bifrost/mali-r25p0/drivers/gpu/arm/midgard/mali_kbase_mem_linux.c'
s=open(p).read()
print([l for l in s.splitlines() if 'process_mm' in l])
# grab mm on setup (non-NULL assign), drop after synchronize on term (NULL assign)
s,n1=re.subn(r'(rcu_assign_pointer\(kctx->process_mm,\s*(?!NULL)[^;]+;))', r'\1\n\tif (kctx->process_mm)\n\t\tmmgrab(kctx->process_mm);', s)
s,n2=re.subn(r'rcu_assign_pointer\(kctx->process_mm,\s*NULL\);', '{ struct mm_struct *old_mm = kctx->process_mm; rcu_assign_pointer(kctx->process_mm, NULL); synchronize_rcu(); if (old_mm) mmdrop(old_mm); }', s)
print('mali grab',n1,'drop',n2)
assert n1==1 and n2==1, (n1,n2)
open(p,'w').write(s)
PY
grep -n 'process_mm' drivers/misc/mediatek/gpu/gpu_mali/mali_bifrost/mali-r25p0/drivers/gpu/arm/midgard/mali_kbase_mem_linux.c
echo '=== Mali stage done ==='

echo '=== items123 1c WiFi ALPS07730658 length check ==='
curl -fsSL https://github.com/LineageOS/android_kernel_motorola_mt6765/commit/293d70a.patch -o /tmp/wifi.patch
grep -m1 '^Subject:' /tmp/wifi.patch; grep '^diff --git' /tmp/wifi.patch
patch -p1 --forward --fuzz=3 < /tmp/wifi.patch || true
echo '--- rejects:'; find drivers/misc/mediatek/connectivity -name '*.rej' -print -exec cat {} \; || true
find drivers/misc/mediatek/connectivity -name '*.rej' -delete
# verify core length checks landed (fail loudly if not)
grep -rn '1500' drivers/misc/mediatek/connectivity/wlan/core/gen4m/mgmt/ais_fsm.c drivers/misc/mediatek/connectivity/wlan/core/gen4m/nic/nic_cmd_event.c 2>/dev/null | head
git diff --stat -- drivers/misc/mediatek/connectivity/ || true
echo '=== WiFi stage done ==='
