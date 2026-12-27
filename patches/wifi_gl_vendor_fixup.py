#!/usr/bin/env python3
import pathlib, sys
GV = pathlib.Path('drivers/misc/mediatek/connectivity/wlan/core/gen4m/os/linux/gl_vendor.c')
PATCH = pathlib.Path('/tmp/wifi.patch')
FUNC = 'mtk_cfg80211_vendor_string_cmd'
UNCAPPED = 'return mtk_cfg80211_process_str_cmd(wiphy, wdev, cmd, data_len);'
CAPPED = '(data_len > strlen(cmd)) ? strlen(cmd) : data_len'

def pre():
    s = GV.read_text(); p = PATCH.read_text()
    print('gl_vendor lines', len(s.splitlines()), 'func', s.count(FUNC), 'uncapped', s.count(UNCAPPED))
    for i, l in enumerate(s.splitlines(), 1):
        if 535 <= i <= 545: print(i, l)
    if FUNC in s:
        print('vendor_string_cmd present: keep upstream hunk2')
        return
    lines = p.splitlines(True); out = []; i = 0; dropped = 0
    while i < len(lines):
        if lines[i].startswith('diff --git') and 'gl_vendor.c' in lines[i]:
            while i < len(lines) and not lines[i].startswith('@@'):
                out.append(lines[i]); i += 1
            while i < len(lines) and lines[i].startswith('@@'):
                j = i + 1
                while j < len(lines) and not lines[j].startswith('@@') and not lines[j].startswith('diff --git'):
                    j += 1
                hunk = ''.join(lines[i:j])
                if FUNC in hunk or 'process_str_cmd' in hunk:
                    dropped += 1; print('dropping inapplicable gl_vendor hunk:', lines[i].strip())
                else:
                    out.extend(lines[i:j])
                i = j
        else:
            out.append(lines[i]); i += 1
    assert dropped == 1, dropped
    PATCH.write_text(''.join(out))
    print('hunk2 N/A: no vendor_string_cmd/process_str_cmd call site in mt6768 gen4m; data_len cap has nothing to apply to')

def post():
    s = GV.read_text()
    if UNCAPPED in s:
        assert s.count(UNCAPPED) == 1
        s = s.replace(UNCAPPED, 'return mtk_cfg80211_process_str_cmd(wiphy, wdev, cmd,\n\t\t\t' + CAPPED + ');')
        GV.write_text(s); print('manual fixup applied capped data_len')
    print('post func', s.count(FUNC), 'uncapped', s.count(UNCAPPED), 'capped', s.count(CAPPED))
    assert UNCAPPED not in s
    assert FUNC not in s or CAPPED in s
    for g in ('g_GetResultsBufferedCnt', 'g_GetResultsCmdCnt'):
        print(g, s.count(g)); assert g not in s, g
    rej = list(pathlib.Path('drivers/misc/mediatek/connectivity').rglob('*.rej'))
    print('rejects remaining', rej); assert not rej
    print('WIFI_GL_VENDOR_OK')

if __name__ == '__main__':
    {'pre': pre, 'post': post}[sys.argv[1]]()
