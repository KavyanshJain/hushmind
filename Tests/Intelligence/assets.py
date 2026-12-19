"""Explicit, pinned downloads. No model hub SDK, credentials or implicit cache."""
import hashlib, json, os, pathlib, shutil, subprocess, sys

P = pathlib.Path
root = P(__file__).resolve().parents[2]
base = root / ".local/intelligence"
pins = json.loads((P(__file__).parent / "models.json").read_text())
inventory = base / "manifests/models.json"

def digest(path):
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(4 << 20), b""):
            h.update(chunk)
    return h.hexdigest()

def persist(rows):
    tmp = inventory.with_suffix(".new")
    tmp.write_text(json.dumps(rows, indent=2) + "\n")
    os.replace(tmp, inventory)

def acquire():
    for sub in ["models", "manifests", "downloads", "runtime", "results"]:
        (base / sub).mkdir(exist_ok=True, parents=True)
    old = json.loads(inventory.read_text()) if inventory.exists() else {}
    for item in pins:
        repo, rev, name = (item[k] for k in ("repository", "revision", "file"))
        dest = base / "models" / name
        partial = (base / "downloads" / name).with_suffix(".gguf.partial")
        url = f"https://huggingface.co/{repo}/resolve/{rev}/{name}"
        row = old.setdefault(item["id"], dict(item, preexisting=dest.exists(), path=str(dest),
            url=url, purpose="offline candidate evaluation", depends="3.2B.2 "+item["id"],
            retention="Keep pending approval. Removing disables this candidate until downloaded again."))
        assert row["sha256"] == item["sha256"] and row["url"] == url
        src = dest if dest.exists() else partial
        row.update(status="verifying" if dest.exists() else "pending")
        persist(old)
        try:
            if not dest.exists() and (not src.exists() or src.stat().st_size < item["bytes"]):
                assert shutil.disk_usage(base).free > item["bytes"] + 12_000_000_000
                meta = base / "manifests" / (repo.split("/")[1] + ".json")
                if not meta.exists():
                    subprocess.run(["curl","-q","-fsSL",f"https://huggingface.co/api/models/{repo}/revision/{rev}?blobs=true","-o",str(meta)],check=True)
                info = json.loads(meta.read_text())
                found = next(x for x in info["siblings"] if x["rfilename"] == name)
                if (info["sha"], info["id"], found["size"], found["lfs"]["sha256"], info["cardData"]["license"]) != (rev,repo,item["bytes"],item["sha256"],"apache-2.0"):
                    raise RuntimeError("metadata mismatch")
                row.update(status="downloading", partial=str(partial))
                persist(old)
                subprocess.run(["curl","-q","--proto","=https","--proto-redir","=https","-fsSL","--retry","4",
                                "--connect-timeout","20","--speed-limit","4096","--speed-time","90","-C","-",
                                "-o",str(partial),url],check=True)
            row.update(actual=src.stat().st_size, actual_sha256=digest(src))
            if (row["actual"],row["actual_sha256"]) != (item["bytes"],item["sha256"]):
                raise RuntimeError("integrity mismatch")
            if src != dest:
                src.rename(dest)
            row.pop("partial",None)
            row.update(status="verified")
            print(item["id"],"verified",row["actual"],flush=True)
        except Exception as e:
            row.update(status="retained for inspection",actual=src.stat().st_size if src.exists() else 0)
            print(item["id"],type(e).__name__,str(e),flush=True)
        finally:
            persist(old)
    if any(r["status"]!="verified" for r in old.values()):
        sys.exit(1)

if __name__ == "__main__" and sys.argv[1:] == ["fetch"]:
    acquire()
