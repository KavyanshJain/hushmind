"""Release timing and idle cost of one candidate. Run separately from speech."""
import json, sys, time
from runner import (results, here, launch, query, request, receive, approved, exclusive,
                    write, snapshot, require_capacity, digest, compatible_sources)
from report import destination

def main(name):
    folder=results/'lifecycle'/name
    folder.mkdir(exist_ok=True,parents=True)
    entries=json.loads((here/'Corpus/development.json').read_text())
    fixture=request(entries[1]['text'],'O2')
    model=approved(name)
    fingerprints=[digest(json.dumps([fixture,model["actual_sha256"],src]).encode()) for src in compatible_sources()]
    fingerprint=fingerprints[0]
    checks={}
    for test in ['cancel','malformed','0','15','30','60']:
        path=folder/(test+'.json')
        if path.exists():
            checks[test]=json.loads(path.read_text())
            assert checks[test]['fingerprint'] in (fingerprints if test=='cancel' else [fingerprint])
            continue
        require_capacity()
        result={'before':snapshot(),'fingerprint':fingerprint}
        start=time.monotonic()
        p=launch(model)
        try:
            result['load']=receive(p,50)
            result['load_to_ready_ms']=1000*(time.monotonic()-start)
            assert result['load']['ready']
            if test=='cancel':
                p.stdin.write(json.dumps(fixture).encode()+b"\n")
                time.sleep(.12)
                start=time.monotonic()
                p.kill()
                assert p.wait(timeout=5)==-9
                result['cancel_ms']=1000*(time.monotonic()-start)
                result['no_prediction']=not p.stdout.read()
            elif test=='malformed':
                assert query(p,"invalid") == {"ok":False,"failure":"worker"}
                assert p.wait(timeout=5)==70
                result['rejected']=True
            else:
                response=query(p,fixture)
                result['process']={k:v for k,v in response.items() if k!='output'}
                start=time.monotonic()
                time.sleep(int(test))
                result['idle_end']=query(p,'sample')
                result['idle_ms']=1000*(time.monotonic()-start)
                start=time.monotonic()
                result['unload']=query(p,'quit')
                assert p.wait(timeout=10)==0
                result['quit_ms']=1000*(time.monotonic()-start)
            result['after']=snapshot()
            write(path,result)
            checks[test]=result
            print(name,test,'complete',flush=True)
        finally:
            if p.poll() is None: p.kill(); p.wait()
    destination.mkdir(exist_ok=True,parents=True)
    for record in checks.values():
        for key in ('before','after'):
            obs=record[key]
            obs['no_warning']='No thermal warning' in obs.pop('thermal')
    (destination/('lifecycle-'+name+'.json')).write_text(json.dumps(checks,indent=2)+'\n')

if __name__=='__main__':
    with exclusive(): main(sys.argv[1])
