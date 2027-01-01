#!/bin/bash
# Checks bin/arrack-select with made-up games, graphics cards and reset reports. Draws nothing.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd); t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
python3 - "$here/bin/arrack-select" "$t" <<'PY'
import json, os, stat, struct, subprocess, sys, time
from importlib.machinery import SourceFileLoader
from pathlib import Path
import importlib.util
sys.dont_write_bytecode = True
tool, tmp = Path(sys.argv[1]), Path(sys.argv[2])
spec = importlib.util.spec_from_loader('sel', SourceFileLoader('sel', str(tool)))
sel = importlib.util.module_from_spec(spec); spec.loader.exec_module(sel)

def pe(path, normal=(), delayed=(), wide=True, old=False, extra=b''):
    """A minimal Windows program: one section at 0x1000, stored at 0x400."""
    base = 0x140000000 if wide else 0x400000
    body = bytearray(0x1000)
    names = 0x800
    def name(s):
        nonlocal names
        body[names:names + len(s) + 1] = s.encode() + b'\0'
        names += len(s) + 1
        return 0x1000 + names - len(s) - 1
    for i, n in enumerate(normal):
        struct.pack_into('<5I', body, 20 * i, 1, 0, 0, name(n), 1)
    for i, n in enumerate(delayed):
        struct.pack_into('<8I', body, 0x400 + 32 * i, 0 if old else 1, name(n) + (base if old else 0), *[0] * 6)
    optsize = (112 if wide else 96) + 16 * 8
    head = bytearray(0x400)
    head[:2] = b'MZ'; struct.pack_into('<I', head, 0x3c, 0x80); head[0x80:0x84] = b'PE\0\0'
    struct.pack_into('<HH', head, 0x84, 0x8664 if wide else 0x14c, 1); struct.pack_into('<H', head, 0x94, optsize)
    o = 0x98
    struct.pack_into('<H', head, o, 0x20b if wide else 0x10b)
    struct.pack_into('<Q' if wide else '<I', head, o + (24 if wide else 28), base)
    dirs = o + (112 if wide else 96); struct.pack_into('<I', head, dirs - 4, 16)
    if normal: struct.pack_into('<II', head, dirs + 8, 0x1000, 40)
    if delayed: struct.pack_into('<II', head, dirs + 8 * 13, 0x1400, 64)
    struct.pack_into('<4I', head, o + optsize + 8, 0x1000, 0x1000, 0x1000, 0x400)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(bytes(head + body) + extra)
    return path

def apis(p): return sel.game_apis(p)[0]
assert apis(pe(tmp / 'a/g.exe', ['KERNEL32.dll', 'D3D11.dll'])) == ['DirectX 11']
assert apis(pe(tmp / 'b/g.exe', ['kernel32.dll'], ['d3d12.dll', 'd3d11.dll'])) == ['DirectX 12', 'DirectX 11']
assert apis(pe(tmp / 'c/g.exe', ['d3d9.dll'], wide=False)) == ['DirectX 9']
assert apis(pe(tmp / 'd/g.exe', [], ['d3d12.dll'], wide=False, old=True)) == ['DirectX 12']
pe(tmp / 'e/UnityPlayer.dll', ['opengl32.dll'], extra='d3d11.dll'.encode('utf-16-le'))
assert sel.game_apis(pe(tmp / 'e/g.exe', ['UnityPlayer.dll'])) == (['DirectX 11'], 'UnityPlayer.dll')
assert apis(pe(tmp / 'f/g.exe', ['opengl32.dll'])) == ['OpenGL']
assert apis(pe(tmp / 'vk/g.exe', ['vulkan-1.dll'], extra=b'd3d11.dll')) == ['Vulkan']
assert apis(pe(tmp / 'vk2/g.exe', extra=b'd3d11.dll\0vulkan-1.dll')) == ['DirectX 11', 'Vulkan']
for bad in (b'', b'MZ', b'not a program' * 99, pe(tmp / 'x.exe', ['d3d11.dll']).read_bytes()[:0x500]):
    (tmp / 'bad.exe').write_bytes(bad); apis(tmp / 'bad.exe')

def pick(apis, metal3=True, failed={}, allow=False, have=('run', 'patched', 'dx12', 'accelvk'), build='25G450'):
    return sel.choose(apis, 'g.exe', 'AMD Navi21', metal3, build, failed, allow, lambda e: e in have)
d12, d11, d9 = ['DirectX 12'], ['DirectX 11'], ['DirectX 9']
assert pick(d11)[0] == 'patched' and 'DXMT' in pick(d11)[1]
assert pick(['DirectX 11', 'Vulkan'])[0] == 'patched' and "Wine's Vulkan" in pick(['DirectX 11', 'Vulkan'])[1]
assert pick(d11, have=('run',))[0] == 'run'
assert 'needs Metal 3' in pick(d11, metal3=False)[1]
assert pick(d9)[0] == 'patched' and "Wine's own" in pick(d9)[1]
assert pick([])[0] == 'patched'
assert pick(d12)[0] == 'patched' and 'ARRACK_AUTO_DX12' in pick(d12)[1]  # never on by itself
assert pick(d12, allow=True)[0] == 'dx12'
assert pick(d12, allow=True, metal3=None)[0] == 'patched'
assert pick(d12, allow=True, have=('patched',))[0] == 'patched'
assert pick(d12 + d11, allow=True)[0] == 'patched'
assert pick(d12, allow=True, failed={'dx12': 'x'})[0] == 'patched'
# AccelVK: off even when installed, and once on, only for a tested card and system.
assert sel.ACCELVK['enabled'] is False and not sel.ACCELVK['tested']
sel.ACCELVK['enabled'] = True
assert pick(d11)[0] == 'patched'
sel.ACCELVK['tested'] = {('AMD Navi21', '25G450')}
assert pick(d11, build='25G332')[0] == 'patched'
assert pick(d11, build=None)[0] == 'patched'
from unittest.mock import patch
for value, expected in [('25G450\n', '25G450'), ('26', None), ('', None)]:
    with patch.object(subprocess, 'check_output', return_value=value):
        assert sel.macos_build() == expected
with patch.object(subprocess, 'check_output', side_effect=OSError()):
    assert sel.macos_build() is None
assert pick(d11)[0] == pick(d12)[0] == 'accelvk' and pick(d9)[0] == 'patched'
assert pick(d11, failed={'accelvk': 'x'})[0] == 'patched'
sel.ACCELVK.update(enabled=False, tested=set())

# The whole program in a stand-in Arrack folder, with a stand-in ioreg.
repo = tmp / 'repo'; (repo / 'bin').mkdir(parents=True); (repo / 'bin/arrack-select').write_bytes(tool.read_bytes())
def script(p, text): p.parent.mkdir(parents=True, exist_ok=True); p.write_text('#!/bin/bash\n' + text); p.chmod(0o755)
for e in ('run', 'patched', 'dx12', 'accelvk'): script(repo / f'engine/{e}/bin/wine', '')
card = tmp / 'card'; script(tmp / 'path/ioreg', f'cat "{card}"\n')
reports = tmp / 'reports'; reports.mkdir(); state = tmp / 'state.json'
def run(exe, **env):
    r = subprocess.run([sys.executable, repo / 'bin/arrack-select', '--state', state, exe], capture_output=True, text=True,
        env={**os.environ, 'PATH': f"{tmp / 'path'}:{os.environ['PATH']}", 'ARRACK_REPORTS': str(reports), **env})
    assert r.returncode == 0, r.stderr
    return r.stdout.strip(), r.stderr
navi = '"IOClass" = "AMDRadeonX6000_AMDNavi21GraphicsAccelerator"\n'
card.write_text('"IOClass" = "IntelAccelerator"\n' + navi)
out, err = run(tmp / 'a/g.exe'); assert out == 'patched' and 'AMD Navi21, DirectX 11 (from g.exe): DXMT' in err, err
card.write_text('"IOClass" = "AMDRadeonX4000_AMDEllesmereGraphicsAccelerator"\n')
assert 'needs Metal 3' in run(tmp / 'a/g.exe')[1]
card.write_text(''); assert run(tmp / 'a/g.exe')[0] == 'patched'
assert not state.exists()
card.write_text(navi); only12 = tmp / 'd/g.exe'; on = {'ARRACK_AUTO_DX12': '1'}
assert run(only12)[0] == 'patched'
old = reports / 'old.gpuRestart'; old.write_text('Application:         wine\n'); os.utime(old, (1, 1))
assert run(only12, **on)[0] == 'dx12'
assert run(only12, ARRACK_LAST_FRAMES='30', **on)[0] == 'dx12'  # drew frames, older reset doesn't count
(reports / 'other.gpuRestart').write_text('Application:         Safari\n')
assert run(only12, ARRACK_LAST_FRAMES='30', **on)[0] == 'dx12'
(reports / 'new.gpuRestart').write_text('Application:         wine\n')
os.utime(reports / 'new.gpuRestart', (time.time() + 5,) * 2)
out, err = run(only12, ARRACK_LAST_FRAMES='30', **on); assert out == 'patched' and 'reset' in err
for f in reports.iterdir(): f.unlink()
assert run(only12, ARRACK_LAST_FRAMES='30', **on)[0] == 'patched'  # remembered
state.unlink(); assert run(only12, **on)[0] == 'dx12'
out, err = run(only12, ARRACK_LAST_FRAMES='0', **on); assert out == 'patched' and "didn't draw" in err
state.write_text('[broken'); assert run(only12, **on)[0] == 'dx12'
# A reset can be reported after Wine exits, leaving Application empty.
report = reports / 'late.gpuRestart'
header = 'Application:     \nPath:    \nRestart Channel: 41 GFX\n' + 'x' * 5000 + '\n'
pending = '  FirstPendingCB: PID = 46470, Name = wine; SubmitContext = Unknown\n'
report.write_text(header + '[41] Channel: GFX (HW [00])\n[42] Channel: GFX (HW [00])\n' + pending)
os.utime(report, (time.time() + 5,) * 2)
assert run(only12, **on)[0] == 'dx12'
report.write_text(header + '[41] Channel: GFX (HW [00])\n  Sent to HW: TS = 1\n' + pending)
os.utime(report, (time.time() + 5,) * 2)
out, err = run(only12, **on); assert out == 'patched' and 'reset' in err
for f in reports.iterdir(): f.unlink()

# AccelVK chosen by hand: only the tested card and macOS build, and not again after a reset.
import plistlib
def cards(device=0x73bf, revision=0xc1, driver='AMDRadeonX6000_AMDNavi21GraphicsAccelerator', count=1):
    raw = lambda n: n.to_bytes(4, 'little')
    pci = [{'vendor-id': raw(0x1002), 'device-id': raw(device), 'revision-id': raw(revision),
            'IORegistryEntryChildren': [{'IORegistryEntryID': 70 + i}]} for i in range(count)]
    (tmp / 'gpu.plist').write_bytes(plistlib.dumps([{'IORegistryEntryID': 70 + i, 'IOClass': driver} for i in range(count)]))
    (tmp / 'pci.plist').write_bytes(plistlib.dumps(pci))
script(tmp / 'path/ioreg', f'case "$*" in *IOPCIDevice*) cat "{tmp}/pci.plist" ;; *) cat "{tmp}/gpu.plist" ;; esac\n')
one, saved = tmp / 'game/accelvk.json', tmp / 'game/settings'
(tmp / 'sel.py').write_text(f"""import sys
from importlib.machinery import SourceFileLoader
sys.dont_write_bytecode = True
m = SourceFileLoader('m', {str(tool)!r}).load_module()
m.macos_build = lambda: sys.argv.pop()
sys.argv[1:] = ['--accelvk', {str(one)!r}, {str(saved)!r}, sys.argv[1]]
m.main()
""")
def ask(build='25G450'):
    r = subprocess.run([sys.executable, '-W', 'ignore', tmp / 'sel.py', build], capture_output=True, text=True,
        env={**os.environ, 'PATH': f"{tmp / 'path'}:{os.environ['PATH']}", 'ARRACK_REPORTS': str(reports), 'ARRACK_LAST_FRAMES': '0'})
    return r.returncode, r.stdout, r.stderr
for wrong in ({'device': 0x73a5}, {'revision': 0xc0}, {'driver': 'AMDRadeonX6000_AMDNavi23GraphicsAccelerator'}, {'count': 2}, {'count': 0}):
    cards(**wrong); code, out, err = ask(); assert code == 1 and not out and 'only runs on' in err, (wrong, err)
cards(); assert ask('25G451')[0] == 1 and not one.exists()
code, out, err = ask(); assert code == 0 and 'ARRACK_N21_ID=70\n' in out, err
assert ask()[0] == 0
report.write_text('Application:         wine\n'); os.utime(report, (time.time() + 5,) * 2)
code, out, err = ask(); assert code == 1 and not out and 'reset' in err and 'save the game settings' in err, err
assert ask()[0] == 1  # stays off
saved.write_text(''); os.utime(saved, (time.time() + 9,) * 2); assert ask()[0] == 0
one.write_text('[broken'); saved.unlink(); assert ask()[0] == 1
(tmp / 'pci.plist').write_text('junk'); assert ask()[0] == 1
print('graphics selector checks passed')
PY
