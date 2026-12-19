"""Read-only inventory of known project assets. Writes only the ignored manifest."""
import json, subprocess
from pathlib import Path
from assets import root, base, digest, inventory

manifest=base/'manifests'
rev='7b923e60af99239b876f33c192b736623ab573cf'
archive=base/'downloads/llama.tar.gz'
tool=base/'runtime'
source='https://github.com/ggml-org/llama.cpp'
rows=[]
def add(path,reason,retention,preexisting=False,**kwargs):
    if not path.exists(): return
    kib=int(subprocess.check_output(['du','-sk',path],text=True).split()[0])
    row=dict(path=str(path),name=path.name,purpose=reason,retention=retention,preexisting=preexisting,
             allocated_kib=kib,status='present',**kwargs)
    if path.is_file():
        row.update(actual=path.stat().st_size,actual_sha256=digest(path))
        if 'sha256' in row:
            assert row['actual_sha256']==row['sha256'] and row['actual']==row['bytes']
            row['status']='verified'
    rows.append(row)

def main():
    for item in json.loads(inventory.read_text()).values():
        assert item['status']=='verified'
        rows.append(item)
    add(archive,'llama.cpp source archive','Optional with approval. Re-fetch to rebuild after deleting extracted source.',
        bytes=41303644,sha256='f9de435f3b356d0be32198a3db551c100dcf2f6a4c85afb9c0f69a986a422fc0',
        repository=source,url='https://codeload.github.com/ggml-org/llama.cpp/tar.gz/'+rev,revision=rev,license='MIT')
    add(tool/('llama.cpp-'+rev),'llama.cpp extracted source','Optional with approval. Re-extract archive before building.',
        repository=source,revision=rev,license='MIT')
    add(tool/'build','Metal worker and objects','Keep to run models. Rebuild from pinned source if removed with approval.')
    add(tool/'build/hm-infer','Signed worker inside build','Required for experiments only. Rebuild via build.sh.',revision=rev)
    wheel=next(x for x in json.loads((manifest/'cmake.json').read_text())['urls']
               if x['filename']=='cmake-4.3.0-py3-none-macosx_10_10_universal2.whl')
    for folder in ('uv-tools','uv-cache'):
        add(tool/folder,'Private CMake install' if folder=='uv-tools' else 'uv dependency cache',
            'Optional with approval. Reinstall CMake for compilation if needed.',
            repository='https://pypi.org/project/cmake/4.3.0/',url=wheel['url'],file=wheel['filename'],
            revision='4.3.0',license='BSD-3-Clause',published_bytes=wheel['size'],
            published_sha256=wheel['digests']['sha256'],actual_archive_sha256=None,
            note='uv extracted the wheel. Only installed footprint and published archive metadata available.')
    for folder in ('logs','results','speech','manifests','runtime/metal-cache'):
        add(base/folder,'Local 3.2B.2 '+folder,'Keep results and manifests for resumption. Other scratch recreatable after approval.')
    for file in ('native','frozen','Frozen.swift'):
        add(tool/file,'Rule comparison','Regenerate with compare.sh after approval.')
    add(root/'.local/models/ggml-base.bin','Whisper base','Keep for app builds and offline speech.',True,
        license='MIT',revision='fb5ed9369c26eaf08392504d8446da431e0fffb9',bytes=147951465,
        url='https://huggingface.co/ggerganov/whisper.cpp/blob/fb5ed9369c26eaf08392504d8446da431e0fffb9/ggml-base.bin')
    add(root/'.local/whisper-cli','Whisper executable','Keep for app builds and offline speech.',True,
        license='MIT',revision='v1.9.6',url='https://github.com/ggml-org/whisper.cpp/releases/tag/v1.9.6')
    build=root/'.build'
    for name in ['b1/prior','b2/prior','b2/retained-qa','Experiments/3.2A/Hushmind Lab.app']:
        add(build/name,'Signed application or retained copy','Keep. Rebuilding can change signing identity.',name=='b1/prior')
    for name in ['QADerived','LabDerivedData','b2/modules','integrity-cache','b1/cache','Acceptance']:
        add(build/name,'Lab development and testing','Keep existing caches. Do not remove previously signed applications.',name!='b2/modules')
    # Enumerate only newly generated QA scratch directories explicitly reported by the harness.
    qa=set()
    for log in (base/'logs').glob('*.log'):
        for line in log.read_text(errors='ignore').splitlines():
            if line.startswith('QA output '):
                path=Path(line[10:])
                if path.parent==build and path.name.startswith('acceptance.') and not path.is_symlink():
                    qa.add(path)
    for path in sorted(qa):
        add(path,'New fictional integration test','After approval, only once unmounted and checks and captures archived.')
    for name in ('b2/previews','b2/preserve'):
        add(build/name,'Local verification','Rebuild or regenerate previews after approval.')
    add(base,'Aggregate. Contains other rows.','Retain pending review. Sizes before APFS sharing.')
    (manifest/'storage.json').write_text(json.dumps(rows,indent=2)+'\n')
    print('inventory items',len(rows),'new QA dirs',len(qa),'intelligence KiB',rows[-1]['allocated_kib'])
if __name__=='__main__': main()
