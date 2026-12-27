#!/usr/bin/env bash
set -euo pipefail
echo '=== MGLRU only on items123 base106 ==='
echo 'source: seriaTvT/kernel_mt6893 merge eaa03a7 (bp/mglru, final upstream, 57 files) vs 7a9d826'
curl -fsSL 'https://github.com/seriaTvT/kernel_mt6893/compare/7a9d826..eaa03a7.patch' -o /tmp/mglru-full.patch
wc -l /tmp/mglru-full.patch
grep -c '^diff --git' /tmp/mglru-full.patch
python3 - <<'PY'
import re
src=open('/tmp/mglru-full.patch').read()
parts=re.split(r'(?m)(?=^diff --git )',src)
kept=[];dropped=[]
for p in parts:
    if not p.startswith('diff --git '):
        continue
    m=re.match(r'diff --git a/(\S+) b/(\S+)',p)
    path=m.group(2) if m else '?'
    if path.startswith(('arch/x86/','arch/s390/','arch/openrisc/')) or 'chopin' in path:
        dropped.append(path)
    else:
        kept.append(p)
open('/tmp/mglru.patch','w').write(''.join(kept))
print('kept',len(kept),'dropped',dropped)
PY
grep '^diff --git' /tmp/mglru.patch
patch -p1 --fuzz=3 --forward < /tmp/mglru.patch || true
echo '--- rejects ---'
find . -name '*.rej' -print
if [ -n "$(find . -name '*.rej' -print -quit)" ]; then
  find . -name '*.rej' -exec sh -c 'echo "== $1"; cat "$1"' _ {} \;
  echo 'MGLRU REJECTS - FAIL'
  exit 1
fi
grep -q '^config LRU_GEN$' mm/Kconfig
grep -q 'lru_gen' mm/vmscan.c
D=arch/arm64/configs/merlin_defconfig
sed -i '/CONFIG_LRU_GEN/d' "$D"
cat >> "$D" <<'EOF'
CONFIG_LRU_GEN=y
CONFIG_LRU_GEN_STATS=y
# CONFIG_LRU_GEN_ENABLED is not set
EOF
grep -n LRU_GEN "$D"
echo 'MGLRU applied clean, boots disabled (runtime toggle /sys/kernel/mm/lru_gen/enabled)'
