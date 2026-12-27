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
python3 $GITHUB_WORKSPACE/patches/wifi_gl_vendor_fixup.py pre
patch -p1 --forward --fuzz=3 < /tmp/wifi.patch || true
echo '--- rejects:'; find drivers/misc/mediatek/connectivity -name '*.rej' -print -exec cat {} \; || true
find drivers/misc/mediatek/connectivity -name '*.rej' -delete
python3 $GITHUB_WORKSPACE/patches/wifi_gl_vendor_fixup.py post
grep -rn '1500' drivers/misc/mediatek/connectivity/wlan/core/gen4m/mgmt/ais_fsm.c drivers/misc/mediatek/connectivity/wlan/core/gen4m/nic/nic_cmd_event.c 2>/dev/null | head
git diff --stat -- drivers/misc/mediatek/connectivity/ || true
echo '=== item1 done no MGLRU ==='

echo '=== 2 WireGuard ==='
rm -rf /tmp/wg && git clone -q --depth 1 https://github.com/WireGuard/wireguard-linux-compat /tmp/wg
/tmp/wg/kernel-tree-scripts/create-patch.sh > /tmp/wg.patch; wc -l /tmp/wg.patch
git apply --check /tmp/wg.patch && git apply /tmp/wg.patch
echo '=== 3 bundle defconfig ==='
cat >> arch/arm64/configs/merlin_defconfig <<'CFG'
CONFIG_WIREGUARD=y
CONFIG_USB_CONFIGFS_F_HID=y
CONFIG_IP_SET=y
CONFIG_IP_SET_MAX=65534
CONFIG_IP_SET_BITMAP_IP=y
CONFIG_IP_SET_BITMAP_IPMAC=y
CONFIG_IP_SET_BITMAP_PORT=y
CONFIG_IP_SET_HASH_IP=y
CONFIG_IP_SET_HASH_IPMARK=y
CONFIG_IP_SET_HASH_IPPORT=y
CONFIG_IP_SET_HASH_IPPORTIP=y
CONFIG_IP_SET_HASH_IPPORTNET=y
CONFIG_IP_SET_HASH_IPMAC=y
CONFIG_IP_SET_HASH_MAC=y
CONFIG_IP_SET_HASH_NET=y
CONFIG_IP_SET_HASH_NETNET=y
CONFIG_IP_SET_HASH_NETPORT=y
CONFIG_IP_SET_HASH_NETIFACE=y
CONFIG_IP_SET_LIST_SET=y
CONFIG_NETFILTER_XT_SET=y
CONFIG_NETFILTER_NETLINK_QUEUE=y
CONFIG_NETFILTER_XT_TARGET_NFQUEUE=y
CONFIG_NETFILTER_XT_TARGET_HL=y
CONFIG_IP6_NF_TARGET_HL=y
CFG
grep -E 'WIREGUARD|USB_CONFIGFS_F_HID|IP_SET=|NFQUEUE|TARGET_HL' arch/arm64/configs/merlin_defconfig
echo '=== 3 charge limit end threshold ==='
python3 - <<'PY'
import re
# enum
p='include/linux/power_supply.h'; s=open(p).read()
if 'END_THRESHOLD' not in s:
 s=s.replace('POWER_SUPPLY_PROP_CHARGE_CONTROL_LIMIT_MAX,','POWER_SUPPLY_PROP_CHARGE_CONTROL_LIMIT_MAX,\n\tPOWER_SUPPLY_PROP_CHARGE_CONTROL_END_THRESHOLD,',1)
 open(p,'w').write(s)
# sysfs attr
p='drivers/power/supply/power_supply_sysfs.c'; s=open(p).read(); print([l for l in s.splitlines() if 'charge_control' in l])
if 'end_threshold' not in s:
 s=re.sub(r'(POWER_SUPPLY_ATTR\(charge_control_limit_max\);)',r'\1\nPOWER_SUPPLY_ATTR(charge_control_end_threshold);',s,count=1)
 open(p,'w').write(s)
# battery prop + storage
p='drivers/power/supply/mediatek/battery/mtk_battery.c'; s=open(p).read()
print(s[s.find('battery_set_property'):s.find('battery_set_property')+1200])
if 'charge_limit_pct' not in s:
 s=s.replace('static enum power_supply_property battery_props[] = {','static int charge_limit_pct = 100;\nstatic enum power_supply_property battery_props[] = {',1)
 s=s.replace('\tPOWER_SUPPLY_PROP_CAPACITY_LEVEL,','\tPOWER_SUPPLY_PROP_CAPACITY_LEVEL,\n\tPOWER_SUPPLY_PROP_CHARGE_CONTROL_END_THRESHOLD,',1)
 open(p,'w').write(s)
PY
grep -rn 'END_THRESHOLD\|charge_limit_pct' include/linux/power_supply.h drivers/power/supply/power_supply_sysfs.c drivers/power/supply/mediatek/battery/mtk_battery.c
echo '=== items123 done no MGLRU ==='

python3 - <<'PY'
p='drivers/power/supply/mediatek/battery/mtk_battery.c'; s=open(p).read()
if 'val->intval = charge_limit_pct' not in s:
 s=s.replace('case POWER_SUPPLY_PROP_CAPACITY_LEVEL:','case POWER_SUPPLY_PROP_CHARGE_CONTROL_END_THRESHOLD:\n\t\tval->intval = charge_limit_pct;\n\t\tbreak;\n\tcase POWER_SUPPLY_PROP_CAPACITY_LEVEL:')
 i=s.find('battery_set_property'); j=s.find('switch',i); k=s.find('{',j)
 s=s[:k+1]+'\n\tcase POWER_SUPPLY_PROP_CHARGE_CONTROL_END_THRESHOLD:\n\t\tif (val->intval < 50 || val->intval > 100) return -EINVAL;\n\t\tcharge_limit_pct = val->intval;\n\t\treturn 0;'+s[k+1:]
 open(p,'w').write(s)
print('charge cases',s.count('charge_limit_pct'))
PY

bash "$(dirname "$0")/mglru.sh"

