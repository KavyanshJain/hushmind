"""Run the three pinned GGUFs sequentially on fictional fixtures only."""
import contextlib, fcntl, hashlib, json, os, pathlib, selectors, subprocess, sys, time
from requests import request
from assets import digest as file_digest

P = pathlib.Path
here = P(__file__).resolve().parent
root = here.parents[1]
base = root / ".local/intelligence"
binary = base / "runtime/build/hm-infer"
results = base / "results"
def digest(data):
    return hashlib.sha256(data).hexdigest()

def compatible_sources():
    # This one change only frees the llama objects during exception unwinding.
    # Preserve pre-fix successful predictions. All other changes invalidate the cache.
    current=digest((here/"worker.cpp").read_bytes())
    if current=="0c602de5364a127d3cf5d06f65f134f5b60b6dbf07683218da5aac28304f38e2":
        return [current,"7c6962c1629a3f9746b5de9b7cf99f0d041953a43fc68771ce6449e7bb47ba93"]
    return [current]

def thermal_level():
    import ctypes as c
    objc=c.CDLL("/usr/lib/libobjc.A.dylib")
    foundation=c.CDLL("/System/Library/Frameworks/Foundation.framework/Foundation")
    objc.objc_getClass.restype=objc.sel_registerName.restype=c.c_void_p
    send=objc.objc_msgSend
    send.argtypes=[c.c_void_p,c.c_void_p]
    send.restype=c.c_void_p
    info=send(objc.objc_getClass(b"NSProcessInfo"),objc.sel_registerName(b"processInfo"))
    if not info: raise RuntimeError("no thermal info")
    send.restype=c.c_long
    return send(info,objc.sel_registerName(b"thermalState"))

def require_capacity():
    pressure=subprocess.check_output(["/usr/sbin/sysctl","-n","kern.memorystatus_vm_pressure_level"]).strip()
    level=thermal_level()
    if pressure!=b"1" or level not in (0,1):
        raise RuntimeError(f"deferred for pressure={pressure!r} thermal={level}")

def snapshot():
    def read(*args):
        return subprocess.run(args,capture_output=True,text=True).stdout.strip()
    return {"thermal_level":thermal_level(),"swap":read("/usr/sbin/sysctl","-n","vm.swapusage"),
            "pressure":read("/usr/sbin/sysctl","-n","kern.memorystatus_vm_pressure_level"),
            "thermal":read("/usr/bin/pmset","-g","therm"),
            "battery":read("/usr/bin/pmset","-g","batt").split(";")[0].splitlines()[-1].split("\t")[-1]}

def receive(proc,timeout):
    deadline=time.monotonic()+timeout
    data=bytearray()
    with selectors.DefaultSelector() as sel:
        sel.register(proc.stdout,selectors.EVENT_READ)
        while len(data)<1_048_576:
            left=deadline-time.monotonic()
            if left<=0 or not sel.select(left): raise TimeoutError("worker deadline")
            chunk=os.read(proc.stdout.fileno(),65536)
            if not chunk: raise RuntimeError("worker exited "+str(proc.poll()))
            data.extend(chunk)
            if data.endswith(b"\n"): return json.loads(data)
    raise ValueError("worker response too large")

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
    path=P(model["path"])
    if path.is_symlink() or path.resolve()!=path or file_digest(path)!=pin["sha256"]:
        raise ValueError("weight changed")
    return model

def batch(stage,name,entries,modes):
    model=approved(name)
    jobs=[]
    folder=results/stage/name
    folder.mkdir(exist_ok=True,parents=True)
    for e in entries:
        for mode in modes:
            q=request(e["text"],mode)
            keys=[digest(json.dumps([model["sha256"],src,q],sort_keys=True).encode()) for src in compatible_sources()]
            key=keys[0]
            path=folder/(e["id"]+"-"+mode+".json")
            if path.exists():
                if json.loads(path.read_text())["fingerprint"] not in keys: raise ValueError("changed input, start another run")
            else: jobs.append((e["id"],mode,path,q,key))
    if not jobs: return
    require_capacity()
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
            require_capacity()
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
            if session.exists():
                meta["interrupted"]=True
                meta["after"]=snapshot()
                write(session,meta)

if __name__=="__main__":
    stage,split,n,modes,*names=sys.argv[1:]
    assert split in ("development","validation","evaluation","speech","script")
    data=json.loads((here/"Corpus"/(split+".json")).read_text())
    if stage in ("pilot","examples"):
        data=[data[i] for i in [0,3,6,7,9,10,11,12,14,16,18,20,21,22,23]]
    with exclusive():
        for name in names:
            batch(stage,name,data[:int(n)],modes.split(","))
