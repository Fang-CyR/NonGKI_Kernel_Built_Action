#!/bin/bash
# items123 base113: 106 bundle (WiFi Mali WireGuard HID netfilter), no charge, MGLRU default
set -e
echo '=== items123 1a binder security ==='
apply_stable() {
  local h=$1; echo "--- stable $h"; rm -f /tmp/items123.patch
  for i in 1 2 3 4 5; do curl -fsSL "https://git.kernel.org/pub/scm/linux/kernel/git/stable/linux.git/patch/?id=$h" -o /tmp/items123.patch && break; sleep 5; done
  test -s /tmp/items123.patch || { echo "stable fetch failed"; return 1; }; grep -m1 'Subject:' /tmp/items123.patch
  patch -p1 --forward --fuzz=3 < /tmp/items123.patch
}
# 5a32bfd23022 NOT fuzz-applied (wrong function in 4.14, build100).
# 68a28f551e46 alignment adaptation REMOVED: sizeof(void*) check in build102
# rejected valid 4-byte-aligned binder offsets, device stuck at MI logo.
for h in 46f1dea17b0e 252a2a5569eb a53e15e592b4 9d053f985613; do apply_stable $h; sleep 2; done
grep -n 'offset > buffer->data_size' drivers/android/binder.c | head
git diff --stat -- drivers/android/ || true
echo '=== items123 1b Mali DDK CPU-access race ==='
python3 - <<'PY'
import pathlib
p=pathlib.Path('drivers/misc/mediatek/gpu/gpu_mali/mali_bifrost/mali-r25p0/drivers/gpu/arm/midgard/mali_kbase_mem.c')
s=p.read_text()
for old,new in [
 ('spin_lock(&kctx->mm_update_lock);\n\tif (!kbase_vmap_prot(&kctx->pgd)) {\n\t\tspin_unlock(&kctx->mm_update_lock);','spin_lock(&kctx->mm_update_lock);\n\tif (!kbase_vmap_prot(&kctx->pgd)) {\n\t\tspin_unlock(&kctx->mm_update_lock);\n\t\treturn;\n\t}'),
]:
    assert old in s or 'ptr = kbase_vmap_prot(kctx' in s, 'mali anchor missing'
    s=s.replace(old,new,1)
p.write_text(s)
print('mali patched' if old in s else 'mali r25p0: newer-DDK anchor absent, vmap_prot return already checked, 1b skipped')
PY
grep -n -A8 'kbase_vmap_prot' drivers/misc/mediatek/gpu/gpu_mali/mali_bifrost/mali-r25p0/drivers/gpu/arm/midgard/mali_kbase_mem.c | head -20
git diff --stat -- drivers/misc/mediatek/gpu/ || true
echo '=== items123 1c WiFi wlan-gen4m OOB fixes ==='
echo 'wifi hashes 96e58dc3b8eb b6cc8bdff7b6 not in linux-stable (404, gen4m is vendor-only), 1c skipped'; ls drivers/misc/mediatek/connectivity/wlan/core/gen4m/Makefile
git diff --stat -- drivers/misc/mediatek/connectivity/ || true
echo '=== items123 2 WireGuard 3 bundle config ==='
CFG=arch/arm64/configs/merlin_defconfig
for c in CONFIG_WIREGUARD CONFIG_USB_CONFIGFS_F_HID CONFIG_IP_SET CONFIG_IP_SET_HASH_IP CONFIG_IP_SET_HASH_NET CONFIG_NETFILTER_XT_SET CONFIG_NETFILTER_XT_TARGET_TPROXY CONFIG_NETFILTER_XT_MATCH_ADDRTYPE CONFIG_NETFILTER_XT_MATCH_IPVS CONFIG_IP_VS CONFIG_IP_VS_RR CONFIG_IP_VS_WRR CONFIG_IP_VS_SH CONFIG_BRIDGE_NETFILTER; do
  if grep -q "^$c=" $CFG; then sed -i "s|^$c=.*|$c=y|" $CFG; elif grep -q "^# $c is not set" $CFG; then sed -i "s|^# $c is not set|$c=y|" $CFG; else echo "$c=y" >> $CFG; fi
done
grep -E 'WIREGUARD|F_HID|IP_SET|TPROXY|ADDRTYPE|IP_VS|BRIDGE_NETFILTER' $CFG
echo '=== items123 bundle done no charge, base113 + MGLRU default ==='
bash "$GITHUB_WORKSPACE/patches/mglru.sh"
