"""Build main.dart without QA dataset assets. No concurrent Flutter builds.
Signing credentials are process env only. Restore pubspec on success or failure.
"""
import hashlib,json,os,shutil,subprocess,sys
from datetime import datetime,timezone
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
def main():
    os.chdir(ROOT)
    out=ROOT/'build/releases';out.mkdir(parents=True,exist_ok=True)
    pub=ROOT/'pubspec.yaml';original=pub.read_bytes()
    clean='\n'.join(line for line in original.decode('utf-8').replace('\r\n','\n').split('\n') if not line.startswith('    - docs/dataset/'))
    clean=clean.replace('  integration_test:\n    sdk: flutter\n','')
    if '  integration_test:' in clean:raise SystemExit('Release refused: instrumentation dependency still in temporary manifest')
    lock=ROOT/'pubspec.lock';original_lock=lock.read_bytes()
    env=os.environ.copy()
    internal='--qa-internal' in sys.argv
    env.pop('MYFLOW_QA_BUILD',None);env.pop('MYFLOW_INTERNAL_SIGNING',None)
    if internal:env.update(MYFLOW_QA_BUILD='1',MYFLOW_INTERNAL_SIGNING='1')
    signing=all(env.get(k) for k in ('MYFLOW_KEYSTORE_PATH','MYFLOW_KEY_ALIAS','MYFLOW_STORE_PASSWORD','MYFLOW_KEY_PASSWORD'))
    flutter=shutil.which('flutter')
    if not flutter:raise SystemExit('Flutter unavailable')
    (out/'pubspec.before-release.yaml').write_bytes(original)
    try:
        pub.write_text(clean,encoding='utf-8',newline='')
        with (out/('qa-build.log' if internal else 'build.log')).open('w',encoding='utf-8') as log:
            if subprocess.call([flutter,'pub','get','--offline'],env=env,stdout=log,stderr=subprocess.STDOUT):raise SystemExit('Release dependency setup failed')
            command=[flutter,'build','apk','--no-pub','--release','-t','lib/main.dart','--target-platform','android-arm,android-arm64,android-x64']
            if internal:command.append('--dart-define=API_BASE_URL=http://127.0.0.1:18080')
            code=subprocess.call(command,env=env,stdout=log,stderr=subprocess.STDOUT)
        if code:raise SystemExit('Release failed; see build/releases/build.log')
        apk=ROOT/'build/app/outputs/flutter-apk/app-release.apk'
        if not apk.exists():apk=ROOT/'build/app/outputs/apk/release/app-release-unsigned.apk'
        if not apk.exists():raise SystemExit('APK artifact missing')
        target=out/('MyFlow-V15-QA-internal-release.apk' if internal else ('MyFlow-V15-production-signed.apk' if signing else 'MyFlow-V15-production-unsigned.apk'))
        shutil.copy2(apk,target)
        record=dict(at=datetime.now(timezone.utc).isoformat(),entrypoint='lib/main.dart',application_id='vn.myflow.myflow.qa' if internal else 'vn.myflow.myflow',signing_requested=signing or internal,signing_mode='explicit internal QA only' if internal else ('release keystore' if signing else 'UNSIGNED'),sha256=hashlib.sha256(target.read_bytes()).hexdigest(),artifact=str(target.relative_to(ROOT)),dataset_assets_excluded=True,device_installation='NOT INSTALLED; do not overwrite user data')
        (out/('qa-manifest.json' if internal else 'manifest.json')).write_text(json.dumps(record,indent=2),encoding='utf-8')
        print('Release complete:',target.relative_to(ROOT),'Signing mode:',record['signing_mode'])
    finally:
        pub.write_bytes(original);lock.write_bytes(original_lock)
        with (out/'restore-dependencies.log').open('w',encoding='utf-8') as log:
            restored=subprocess.call([flutter,'pub','get','--offline'],env=os.environ.copy(),stdout=log,stderr=subprocess.STDOUT)
        print('Original pubspec/lock restored; test dependency regeneration status:',restored)
if __name__=='__main__':main()
