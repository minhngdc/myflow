"""Inspect a local APK, without installing it or contacting any service."""
import argparse,json,re,subprocess,zipfile
from pathlib import Path

def main():
    parser=argparse.ArgumentParser();parser.add_argument('apk');parser.add_argument('--package',required=True);args=parser.parse_args()
    apk=Path(args.apk).resolve()
    sdk=Path.home()/'AppData/Local/Android/Sdk/build-tools'
    bins=sorted(p for p in sdk.iterdir() if (p/'aapt.exe').exists())[-1]
    def run(tool,arguments):return subprocess.run([str(bins/tool),*arguments],capture_output=True,encoding='utf-8',errors='replace',timeout=60)
    badging=run('aapt.exe',['dump','badging',str(apk)])
    match=re.search("package: name='([^']+)'",badging.stdout)
    if not match or match.group(1)!=args.package:raise SystemExit('Application ID verification FAILED')
    manifest=run('aapt.exe',['dump','xmltree',str(apk),'AndroidManifest.xml'])
    signature=run('apksigner.bat',['verify','--print-certs',str(apk)])
    failures=[]
    with zipfile.ZipFile(apk) as z:
        if z.testzip():failures.append('ZIP CRC')
        names=z.namelist()
        if any('docs/dataset/' in n or n.endswith('/.env') or 'backend/' in n for n in names):failures.append('fixture/secrets path')
        if any('kernel_blob.bin' in n for n in names):failures.append('debug kernel')
        libs=[n for n in names if n.endswith('/libapp.so')]
        if not libs:failures.append('missing AOT')
        for n in names:
            if n.startswith('classes') and n.endswith('.dex') and b'IntegrationTestPlugin' in z.read(n):failures.append('integration_test native plugin')
        for n in libs:
            body=z.read(n)
            for marker in (b'/__qa/',b'MYFLOW_QA_ONLY',b'PILOT_RESULT:',b'ext.flutter.driver',b'Native Keystore persistence unavailable'):
                if marker in body:failures.append('QA marker in '+n)
            if not args.package.endswith('.qa') and b'http://127.0.0.1:18080' in body:failures.append('QA URL in production')
    text=manifest.stdout
    if 'android:debuggable' in text and re.search(r'android:debuggable[^\n]*0xffffffff',text):failures.append('debuggable manifest')
    if not all(x in text for x in ['ScheduledNotificationReceiver','ScheduledNotificationBootReceiver','ActionBroadcastReceiver']):failures.append('notification receiver missing')
    if not re.search(r'android:allowBackup[^\n]*0x0(?:\s|$)',text):failures.append('backup enabled or unspecified')
    if not args.package.endswith('.qa') and not re.search(r'android:usesCleartextTraffic[^\n]*0x0(?:\s|$)',text):failures.append('production cleartext permitted or unspecified')
    result=dict(application_id=args.package,apk=str(apk),signature_verified=signature.returncode==0,aot_libraries=len(libs),dataset_assets_present=any('docs/dataset/' in n for n in names),qa_markers_absent=not any('QA marker' in f for f in failures),notification_receivers_present='notification receiver missing' not in failures,failures=failures)
    apk.with_suffix('.verification.json').write_text(json.dumps(result,indent=2),encoding='utf-8')
    print(json.dumps(result,indent=2))
    if failures:raise SystemExit(1)
if __name__=='__main__':main()
