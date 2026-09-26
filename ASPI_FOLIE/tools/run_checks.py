#!/usr/bin/env python3
"""Reproduce offline checks. This does not launch Roblox Studio."""
from pathlib import Path
import shutil
import subprocess
import sys
ROOT=Path(__file__).resolve().parents[1]
runner=next((shutil.which(name) for name in ['texlua','lua5.4','lua5.3','lua'] if shutil.which(name)),None)
if not runner:raise SystemExit('Install Lua 5.3+ or TeX Live (texlua) to run the offline tests.')
for test in ['syntax_spec.lua','core_spec.lua','profile_spec.lua','commerce_spec.lua','contract_spec.lua','rankings_spec.lua','runtime_smoke_spec.lua','world_spec.lua','auras_spec.lua']:
    subprocess.run([runner,str(ROOT/'tests'/test)],cwd=ROOT,check=True)
subprocess.run([sys.executable,str(ROOT/'tools/build_place.py')],cwd=ROOT,check=True)
print('Offline checks completed. Execute docs/TESTS_STUDIO.md in the real engine before public launch.')
