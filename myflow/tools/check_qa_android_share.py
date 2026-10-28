"""Exercise only QA: revoked/nonexistent URI (cold/warm), or the exact owned fixture URI."""
import argparse,json,shlex,subprocess,time
from pathlib import Path

def main():
    p=argparse.ArgumentParser();p.add_argument('--serial',required=True);p.add_argument('--stage',choices=['invalid','valid'],required=True);args=p.parse_args()
    root=Path(__file__).resolve().parents[1];out=root/'build/releases'
    adb=Path.home()/'AppData/Local/Android/Sdk/platform-tools/adb.exe';base=[str(adb),'-s',args.serial]
    def run(*a):return subprocess.run(base+list(a),capture_output=True,timeout=45)
    def shell(*a):return run('shell',shlex.join(a)).stdout.decode('utf-8',errors='replace')
    def unlocked():return 'showing=true' not in shell('dumpsys','window','policy')
    def observe(label,delay=8):
        time.sleep(delay)
        top=shell('dumpsys','activity','activities');visible=any('vn.myflow.myflow.qa/' in x for x in top.splitlines() if 'mResumedActivity' in x)
        pid=shell('pidof','vn.myflow.myflow.qa').strip().split()
        log=shell('logcat','-d','--pid='+pid[0],'-s','AndroidRuntime','flutter') if pid else ''
        (out/(label+'.log')).write_text(log,encoding='utf-8')
        result={'label':label,'pid':pid[0] if pid else None,'qa_foreground':visible,'fatal_seen':any(x in log for x in ['FATAL EXCEPTION','Unhandled Exception']),'unlocked':unlocked()}
        if visible and result['unlocked']:
            (out/(label+'.png')).write_bytes(run('exec-out','screencap','-p').stdout)
        return result
    if not unlocked():raise SystemExit('BLOCKED: unlock phone manually; no action performed')
    record=json.loads((out/'MyFlow-V15-QA-internal-release.verification.json').read_text())
    assert record['application_id']=='vn.myflow.myflow.qa' and record['signature_verified'] and not record['failures']
    results=[]
    if args.stage=='invalid':
        shell('am','force-stop','vn.myflow.myflow.qa')
        shell('am','start','-a','android.intent.action.SEND','-t','image/png','--eu','android.intent.extra.STREAM','content://media/external/images/media/-999999','-n','vn.myflow.myflow.qa/vn.myflow.myflow.MainActivity')
        results.append(observe('qa-share-invalid-cold'))
        shell('am','start','-a','android.intent.action.SEND','-t','image/png','--eu','android.intent.extra.STREAM','content://media/external/images/media/-999999','-n','vn.myflow.myflow.qa/vn.myflow.myflow.MainActivity')
        results.append(observe('qa-share-invalid-warm',2))
    else:
        fixture=json.loads((out/'qa-fixture-media.json').read_text());uri=fixture['uri']
        assert uri=='content://media/external/images/media/1000025147' and fixture.get('created_for_this_test') and fixture.get('same_bytes') and not fixture.get('deleted')
        # Data carries the grant in an adb-shell Intent, which does not synthesize ClipData from EXTRA_STREAM.
        shell('am','start','-a','android.intent.action.SEND','-d',uri,'-t','image/png','--eu','android.intent.extra.STREAM',uri,'--grant-read-uri-permission','-n','vn.myflow.myflow.qa/vn.myflow.myflow.MainActivity')
        results.append(observe('qa-share-valid-image',15))
    success=all(x['qa_foreground'] and x['unlocked'] and x['pid'] and not x['fatal_seen'] for x in results)
    if args.stage=='invalid' and len(results)==2:success=success and results[0]['pid']==results[1]['pid']
    record={'stage':args.stage,'process_checks_pass':bool(success),'results':results,'scope':'Valid-image OCR/review content still requires screenshot inspection; no accept/Undo assertion here'}
    (out/('qa-share-'+args.stage+'.json')).write_text(json.dumps(record,indent=2));print(json.dumps(record,indent=2))
    if not success:raise SystemExit(1)
if __name__=='__main__':main()
