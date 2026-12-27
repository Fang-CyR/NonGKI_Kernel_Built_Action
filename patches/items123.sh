#!/bin/bash
set -e
echo '=== 1a binder ==='
apply_stable() { local h=$1; echo "--- $h"; for i in 1 2 3 4 5; do curl -fsSL "https://git.kernel.org/pub/scm/linux/kernel/git/stable/linux.git/patch/?id=$h" -o /tmp/p.patch && break; sleep 5; done; grep -m1 '^Subject:' /tmp/p.patch; patch -p1 --forward --fuzz=3 < /tmp/p.patch; }
# 5a32/68a28 excluded: wrong-function fuzz / alignment boot hang build102
for h in 46f1dea17b0e 252a2a5569eb a53e15e592b4 9d053f985613; do apply_stable $h; sleep 2; done
echo '=== 1b Mali CVE-2023-4211 process_mm lifetime ==='
python3 - <<'PY'
p='drivers/misc/mediatek/gpu/gpu_mali/mali_bifrost/mali-r25p0/drivers/gpu/arm/midgard/mali_kbase_mem_linux.c'
s=open(p).read()
a='rcu_assign_pointer(kctx->process_mm, current->mm);'
b='rcu_assign_pointer(kctx->process_mm, NULL);'
print(s.count(a),s.count(b))
assert s.count(a)==1 and s.count(b)==1
s=s.replace(a,a+'\n\tmmgrab(current->mm);')
s=s.replace(b,'{ struct mm_struct *old_mm = kctx->process_mm; '+b+' synchronize_rcu(); if (old_mm) mmdrop(old_mm); }')
open(p,'w').write(s)
PY
grep -n 'process_mm\|mmgrab\|mmdrop' drivers/misc/mediatek/gpu/gpu_mali/mali_bifrost/mali-r25p0/drivers/gpu/arm/midgard/mali_kbase_mem_linux.c
echo '=== 1c WiFi ALPS07730658 ==='
curl -fsSL https://github.com/LineageOS/android_kernel_motorola_mt6765/commit/293d70a.patch -o /tmp/wifi.patch
grep -m1 '^Subject:' /tmp/wifi.patch; grep '^diff --git' /tmp/wifi.patch
patch -p1 --forward --fuzz=3 < /tmp/wifi.patch || true
echo '--- rejects:'; find drivers/misc/mediatek/connectivity -name '*.rej' -print -exec cat {} \; || true
find drivers/misc/mediatek/connectivity -name '*.rej' -delete
grep -rn '1500' drivers/misc/mediatek/connectivity/wlan/core/gen4m/mgmt/ais_fsm.c drivers/misc/mediatek/connectivity/wlan/core/gen4m/nic/nic_cmd_event.c 2>/dev/null | head
git diff --stat -- drivers/misc/mediatek/connectivity/ || true
echo '=== item1 done no MGLRU ==='
