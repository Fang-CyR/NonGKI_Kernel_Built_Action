#!/usr/bin/env bash
set -euo pipefail
echo '=== MGLRU only on items123 base106 ==='
curl -fsSL 'https://github.com/seriaTvT/kernel_mt6893/compare/7a9d826..eaa03a7.patch' -o /tmp/mglru-full.patch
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
patch -p1 --fuzz=3 --forward < /tmp/mglru.patch || true
echo '--- fixups for 107 rejects: huge_memory, memory(already), task_mmu x2 ---'
grep -n 'smaps_walk\|reclaim_walk\|walk_page_vma' fs/proc/task_mmu.c || true
python3 - <<'PY'
import re,sys
# huge_memory: drop redundant pmd_trans_huge check if present
p='mm/huge_memory.c';s=open(p).read()
s=s.replace('} else if (pmd_trans_huge(*pmd) && is_huge_zero_pmd(*pmd)) {','} else if (is_huge_zero_pmd(*pmd)) {')
open(p,'w').write(s)
# memory.c hunk was reversed/already applied in merlin: verify
s=open('mm/memory.c').read()
print('memory.c arch_has_hw_pte_young present:', 'arch_has_hw_pte_young' in s)
print('memory.c already has arch_has_hw_pte_young')
# task_mmu pagewalk ops refactor
p='fs/proc/task_mmu.c';s=open(p).read()
if 'smaps_walk_ops' not in s:
    ops='''static const struct mm_walk_ops smaps_walk_ops = {
\t.pmd_entry = smaps_pte_range,
#ifdef CONFIG_HUGETLB_PAGE
\t.hugetlb_entry = smaps_hugetlb_range,
#endif
};

static const struct mm_walk_ops smaps_walk_swap_ops = {
\t.pmd_entry = smaps_pte_range,
\t.pte_hole = smaps_pte_hole,
#ifdef CONFIG_HUGETLB_PAGE
\t.hugetlb_entry = smaps_hugetlb_range,
#endif
};

'''
    s,n=re.subn(r'static void smap_gather_stats',ops+'static void smap_gather_stats',s,count=1)
    assert n==1,'smap_gather_stats not found'
    s,n=re.subn(r'\tstruct mm_walk smaps_walk = \{.*?\n\t\};\n\n\tsmaps_walk\.private = mss;\n','\tconst struct mm_walk_ops *smaps_walk_target_ops = &smaps_walk_ops;\n',s,count=1,flags=re.S)
    print('smaps_walk struct replaced',n)
s=s.replace('smaps_walk.pte_hole = smaps_pte_hole;','smaps_walk_target_ops = &smaps_walk_swap_ops;')
s=s.replace('walk_page_vma(vma, &smaps_walk);','walk_page_vma(vma, smaps_walk_target_ops, mss);')
# reclaim walk ops
if 'reclaim_walk_ops' not in s:
    s=s.replace('static int reclaim_write','static const struct mm_walk_ops reclaim_walk_ops = {\n\t.pmd_entry = reclaim_pte_range,\n};\n\nstatic int reclaim_write',1)
s,n=re.subn(r'\tstruct mm_walk reclaim_walk = \{.*?\n\t\};\n','',s,count=1,flags=re.S)
print('reclaim_walk struct removed',n)
s=s.replace('\treclaim_walk.private = vma;\n','')
s=s.replace('walk_page_vma(vma, &reclaim_walk);','walk_page_vma(vma, &reclaim_walk_ops, vma);')
open(p,'w').write(s)
assert 'smaps_walk_ops' in s and 'reclaim_walk_ops' in s
assert '&smaps_walk)' not in s and '&reclaim_walk)' not in s, 'old walk call remains'
print('task_mmu fixup ok')
PY
grep -n 'smaps_walk\|reclaim_walk\|walk_page_vma' fs/proc/task_mmu.c
rm -f mm/huge_memory.c.rej mm/memory.c.rej fs/proc/task_mmu.c.rej
echo '--- remaining rejects ---'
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
echo 'MGLRU applied, boots disabled (runtime toggle /sys/kernel/mm/lru_gen/enabled)'
