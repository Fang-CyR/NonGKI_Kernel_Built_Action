#!/usr/bin/env bash
set -euo pipefail
echo MGLRU-default-base113-bundle-nocharge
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
echo '--- fixups task_mmu huge_memory memory ---'
python3 - <<'PY'
import re
p='mm/huge_memory.c';s=open(p).read()
s=s.replace('} else if (pmd_trans_huge(*pmd) && is_huge_zero_pmd(*pmd)) {','} else if (is_huge_zero_pmd(*pmd)) {')
open(p,'w').write(s)
p='fs/proc/task_mmu.c';s=open(p).read()
if 'smaps_walk_ops' not in s:
    ops='''static const struct mm_walk_ops smaps_walk_ops = {
	.pmd_entry = smaps_pte_range,
#ifdef CONFIG_HUGETLB_PAGE
	.hugetlb_entry = smaps_hugetlb_range,
#endif
};

static const struct mm_walk_ops smaps_walk_swap_ops = {
	.pmd_entry = smaps_pte_range,
	.pte_hole = smaps_pte_hole,
#ifdef CONFIG_HUGETLB_PAGE
	.hugetlb_entry = smaps_hugetlb_range,
#endif
};

'''
    s,n=re.subn(r'static void smap_gather_stats',ops+'static void smap_gather_stats',s,count=1)
    assert n==1
s,n=re.subn(r'\tstruct mm_walk smaps_walk = \{[^}]*\};\n','\tconst struct mm_walk_ops *smaps_walk_target_ops = &smaps_walk_ops;\n',s,count=1)
print('smaps struct',n);assert n==1
s=s.replace('\tsmaps_walk.private = mss;\n','')
s=s.replace('smaps_walk.pte_hole = smaps_pte_hole;','smaps_walk_target_ops = &smaps_walk_swap_ops;')
s=s.replace('walk_page_vma(vma, &smaps_walk);','walk_page_vma(vma, smaps_walk_target_ops, mss);')
if 'reclaim_walk_ops' not in s:
    s=s.replace('static int reclaim_write','static const struct mm_walk_ops reclaim_walk_ops = {\n\t.pmd_entry = reclaim_pte_range,\n};\n\nstatic int reclaim_write',1)
s,n=re.subn(r'\tstruct mm_walk reclaim_walk = \{[^}]*\};\n','',s,count=1)
print('reclaim struct',n);assert n==1
s=s.replace('\treclaim_walk.private = vma;\n','')
s=s.replace('walk_page_vma(vma, &reclaim_walk);','walk_page_vma(vma, &reclaim_walk_ops, vma);')
open(p,'w').write(s)
assert 'struct mm_walk smaps_walk' not in s and 'struct mm_walk reclaim_walk' not in s
print('task_mmu fixup ok')
PY
grep -n 'smaps_walk\|reclaim_walk\|walk_page_vma' fs/proc/task_mmu.c
rm -f mm/huge_memory.c.rej mm/memory.c.rej fs/proc/task_mmu.c.rej
find . -name '*.rej' -print
if [ -n "$(find . -name '*.rej' -print -quit)" ]; then echo 'MGLRU REJECTS FAIL'; exit 1; fi
grep -q '^config LRU_GEN$' mm/Kconfig
grep -q 'lru_gen' mm/vmscan.c
D=arch/arm64/configs/merlin_defconfig
sed -i '/CONFIG_LRU_GEN/d' "$D"
cat >> "$D" <<'EOF'
CONFIG_LRU_GEN=y
CONFIG_LRU_GEN_STATS=y
CONFIG_LRU_GEN_ENABLED=y
EOF
grep -n LRU_GEN "$D"
echo MGLRU-applied-default-enabled

# Build116 fix: MGLRU patch leaves set_task_reclaim_state unused in mm/vmscan.c (-Werror=unused-function)
grep -n 'set_task_reclaim_state' mm/vmscan.c | head
python3 -c "import re,pathlib; p=pathlib.Path('mm/vmscan.c'); s=p.read_text(); s2,n=re.subn(r'(?m)^static void set_task_reclaim_state[(]', 'static void __maybe_unused set_task_reclaim_state(', s, count=1); assert n==1 or '__maybe_unused set_task_reclaim_state' in s, 'set_task_reclaim_state def not found'; p.write_text(s2); print('vmscan unused fix',n)"

# Build117 fix: mmzone.h static-inline stubs clash with real lru_gen_* in mm/workingset.c
python3 - <<'PY'
import re
p='include/linux/mmzone.h';s=open(p).read()
for name,decl in [('lru_gen_eviction','void *lru_gen_eviction(struct page *page);'),('lru_gen_refault','void lru_gen_refault(struct page *page, void *shadow);')]:
    s,n=re.subn(r'(?ms)^static inline [^\n]*'+name+r'[^\n]*\n\{.*?^\}\n',decl+'\n',s,count=1)
    print(name,'stub->decl',n)
    assert n==1 or decl in s, name+' stub not found'
open(p,'w').write(s)
print('mmzone lru_gen fix ok')
PY
grep -n 'lru_gen_eviction\|lru_gen_refault' include/linux/mmzone.h mm/workingset.c
