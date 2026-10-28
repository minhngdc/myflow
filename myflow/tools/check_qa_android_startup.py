"""Install/observe ONLY a verified QA release. Never unlock the phone or touch the production package."""
import argparse,json,re,subprocess,time
from pathlib import Path

def main():
    p=argparse.ArgumentParser();p.add_argument('--serial',required=True);args=p.parse_args()
    root=Path(__file__).resolve().parents[1];out=root/'build/releases';apk=out/'MyFlow-V15-QA-internal-release.apk'
    verified=json.loads(apk.with_suffix('.verification.json').read_text())
    if verified['application_id']!='vn.myflow.myflow.qa' or not verified['signature_verified'] or verified['failures']:raise SystemExit('Refusing unverified/non-QA APK')
    adb=Path.home()/'AppData/Local/Android/Sdk/platform-tools/adb.exe'
    def run(*cmd,timeout=30):return subprocess.run([str(adb),'-s',args.serial,*cmd],capture_output=True,timeout=timeout)
    def read(*cmd):return run(*cmd).stdout.decode('utf-8',errors='replace')
    result={'package':'vn.myflow.myflow.qa','device_model':read('shell','getprop','ro.product.model').strip(),'production_package_installed': 'package:vn.myflow.myflow' in read('shell','pm','list','packages','vn.myflow.myflow')}
    installed=run('install','-r',str(apk),timeout=180)
    if installed.returncode or 'Success' not in installed.stdout.decode(errors='replace'):raise SystemExit('QA install failed (production untouched)')
    result['installed']=True
    def locked():return any('showing=true' in s or 'screenState=SCREEN_STATE_OFF' in s for s in read('shell','dumpsys','window','policy').splitlines())
    if locked():
        result['startup']='BLOCKED_SCREEN_LOCKED';(out/'qa-device-startup.json').write_text(json.dumps(result,indent=2));print(json.dumps(result,indent=2));return
    run('shell','am','force-stop','vn.myflow.myflow.qa')
    result['activity_launch']=read('shell','am','start','-W','-n','vn.myflow.myflow.qa/vn.myflow.myflow.MainActivity').strip()
    time.sleep(10)
    top=read('shell','dumpsys','activity','activities')
    result['qa_foreground']=any('vn.myflow.myflow.qa/' in line for line in top.splitlines() if 'mResumedActivity' in line)
    pid=read('shell','pidof','vn.myflow.myflow.qa').strip().split()
    result['process_alive']=bool(pid)
    if pid and pid[0].isdigit():
        log=read('logcat','-d','--pid='+pid[0],'-s','AndroidRuntime','flutter')
        (out/'qa-startup-logcat.log').write_text(log,encoding='utf-8')
        result['fatal_error_seen']=any(x in log for x in ['FATAL EXCEPTION','Unhandled Exception','Invalid image data'])
    memory=read('shell','dumpsys','meminfo','vn.myflow.myflow.qa')
    match=re.search(r'TOTAL PSS:\s*(\d+)',memory) or re.search(r'^\s*TOTAL\s+(\d+)',memory,re.M)
    result['pss_kb']=int(match.group(1)) if match else None
    if result['qa_foreground'] and not locked():
        shot=run('exec-out','screencap','-p')
        if shot.stdout.startswith(bytes([137,80,78,71])):(out/'qa-release-startup.png').write_bytes(shot.stdout);result['screenshot']='build/releases/qa-release-startup.png'
    result['startup']='FOREGROUND_ALIVE_NO_FATAL_OBSERVED' if result.get('qa_foreground') and result.get('process_alive') and not result.get('fatal_error_seen') else 'NEEDS_REVIEW'
    result['scope']='Short startup observation only, not an extended performance or feature acceptance test'
    (out/'qa-device-startup.json').write_text(json.dumps(result,indent=2));print(json.dumps(result,indent=2))
if __name__=='__main__':main()
