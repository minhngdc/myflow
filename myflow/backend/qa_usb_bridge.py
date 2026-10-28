"""Restore only QA port 18080 if Android USB transport resets. Stop via build/qa_usb_stop."""
import subprocess
import sys
import shutil
import time
from pathlib import Path
adb=shutil.which('adb') or str(Path.home()/'AppData'/'Local'/'Android'/'Sdk'/'platform-tools'/'adb.exe')
selected=sys.argv[1:]
if not selected:raise SystemExit('Pass exactly the device serials selected for QA; no automatic all-device forwarding.')
stop=Path(__file__).parents[1]/'build'/'qa_usb_stop'
print('QA USB bridge watching selected devices, port 18080 only',flush=True)
while not stop.exists():
    for serial in selected:
        try:
            result=subprocess.run([adb,'-s',serial,'reverse','--list'],capture_output=True,text=True,timeout=8)
            if result.returncode==0 and 'tcp:18080 tcp:18080' not in result.stdout:
                restored=subprocess.run([adb,'-s',serial,'reverse','--no-rebind','tcp:18080','tcp:18080'],capture_output=True,timeout=8)
                if restored.returncode==0:print('QA USB mapping restored',flush=True)
        except subprocess.TimeoutExpired:pass
    time.sleep(3)
print('QA USB bridge stopped',flush=True)
