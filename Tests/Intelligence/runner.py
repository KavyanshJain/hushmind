"""Run the three pinned GGUFs sequentially on fictional fixtures only."""
import contextlib, fcntl, hashlib, json, os, pathlib, selectors, subprocess, sys, time
from requests import request

P = pathlib.Path
here = P(__file__).resolve().parent
root = here.parents[1]
base = root / ".local/intelligence"
binary = base / "runtime/build/hm-infer"
results = base / "results"
def digest(data):
    return hashlib.sha256(data).hexdigest()

def snapshot():
    def read(*args):
        return subprocess.run(args,capture_output=True,text=True).stdout.strip()
    return {"swap":read("/usr/sbin/sysctl","-n","vm.swapusage"),
            "pressure":read("/usr/sbin/sysctl","-n","kern.memorystatus_vm_pressure_level"),
            "thermal":read("/usr/bin/pmset","-g","therm"),
            "battery":read("/usr/bin/pmset","-g","batt").split(";")[0].splitlines()[-1].split("\t")[-1]}

def receive(proc,timeout):
    with selectors.DefaultSelector() as sel:
        sel.register(proc.stdout,selectors.EVENT_READ)
        if not sel.select(timeout): raise TimeoutError("worker deadline")
        data=proc.stdout.readline()
    if not data: raise RuntimeError("worker exited "+str(proc.wait()))
    return json.loads(data)

def launch(model):
    canary=base/"manifests/protected.canary"
    canary.write_text("fixture only")
    scratch=base/"runtime/metal-cache"
    scratch.mkdir(exist_ok=True)
    policy="""(version 1)(allow default)(deny network*)
    (deny file-write* (subpath (param "HOME_ROOT")) (subpath "/Volumes"))
    (allow file-write* (subpath (param "SCRATCH")))
    (deny file-read* (subpath (param "HOME_ROOT")) (subpath "/Volumes"))
    (allow file-read* (subpath (param "BINDIR")) (subpath (param "SCRATCH")) (literal (param "MODEL")) (literal (param "BINARY")))"""
    cmd=["/usr/bin/sandbox-exec","-D","SCRATCH="+str(scratch),"-D","HOME_ROOT="+str(P.home()),"-D","MODEL="+model["path"],
         "-D","BINDIR="+str(binary.parent),"-D","BINARY="+str(binary),"-p",policy,str(binary),model["path"],str(canary)]
    return subprocess.Popen(cmd,cwd="/",env={"PATH":"/usr/bin:/bin","HOME":str(P.home()),"TMPDIR":os.environ["TMPDIR"]},
                            stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,bufsize=0)

def query(p,q,timeout=70):
    line=q if isinstance(q,str) else json.dumps(q,ensure_ascii=False,separators=(",",":"))
    p.stdin.write(line.encode()+b"\n")
    return receive(p,timeout)

def write(path,row):
    tmp=path.with_suffix(".tmp")
    tmp.write_text(json.dumps(row,ensure_ascii=False,sort_keys=True)+"\n")
    tmp.replace(path)

@contextlib.contextmanager
def exclusive():
    with (base/"run.lock").open("a+") as f:
        fcntl.flock(f,fcntl.LOCK_EX|fcntl.LOCK_NB)
        yield

def approved(name):
    model=json.loads((base/"manifests/models.json").read_text())[name]
    pin=next(m for m in json.loads((here/"models.json").read_text()) if m["id"]==name)
    if not (model["status"]=="verified" and model["actual_sha256"]==pin["sha256"]
            and model["path"]==str(base/"models"/pin["file"]) and P(model["path"]).stat().st_size==pin["bytes"]):
        raise ValueError("missing verified weight")
    return model

def batch(stage,name,entries,modes):
    model=approved(name)
    jobs=[]
    folder=results/stage/name
    folder.mkdir(exist_ok=True,parents=True)
    for e in entries:
        for mode in modes:
            q=request(e["text"],mode)
            key=digest(json.dumps([model["sha256"],digest((here/"worker.cpp").read_bytes()),q],sort_keys=True).encode())
            path=folder/(e["id"]+"-"+mode+".json")
            if path.exists():
                if json.loads(path.read_text())["fingerprint"]!=key: raise ValueError("changed input, start another run")
            else: jobs.append((e["id"],mode,path,q,key))
    if not jobs: return
    print("start",stage,name,len(jobs),flush=True)
    pre=snapshot()
    session=folder/("session-"+str(time.time_ns())+".json")
    t=time.monotonic()
    p=launch(model)
    try:
        info=receive(p,50)
        print("ready",info,flush=True)
        assert info["ready"] and info["offload_supported"]
        meta={"before":pre,"process_ms":1000*(time.monotonic()-t),"load":info}
        write(session,meta)
        for index,(eid,mode,path,q,key) in enumerate(jobs):
            t=time.monotonic()
            out=query(p,q)
            if "failure" in out: raise RuntimeError("worker rejected input")
            out.update(fingerprint=key,id=eid,mode=mode,roundtrip_ms=(time.monotonic()-t)*1000,cold=index==0)
            write(path,out)
            print(eid,mode,out["ok"],out["output_tokens"],round(out["elapsed_ms"]),flush=True)
        meta["unload"]=query(p,"quit")
        assert p.wait(timeout=10)==0
        meta["after"]=snapshot()
        write(session,meta)
    finally:
        if p.poll() is None:
            p.kill()
            p.wait()

if __name__=="__main__":
    stage,split,n,modes,*names=sys.argv[1:]
    assert split in ("development","validation","evaluation","speech")
    data=json.loads((here/"Corpus"/(split+".json")).read_text())
    if stage=="pilot":
        data=[data[i] for i in [0,3,6,7,9,10,11,12,14,16,18,20,21,22,23]]
    with exclusive():
        for name in names:
            batch(stage,name,data[:int(n)],modes.split(","))
