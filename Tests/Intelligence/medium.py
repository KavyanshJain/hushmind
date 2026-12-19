"""Timing only. Combine short development entries to cover the missing size band."""
import json
from runner import here,results,batch,exclusive
from report import resources,sessions,destination

def main():
    dev=json.loads((here/'Corpus/development.json').read_text())
    pool=[e['text'] for e in dev if e['kind']!='longVoice']
    entries=[]
    for i in range(21):
        text=pool[i]
        for j in range(1,len(pool)):
            if len(text.split())>=48+(i%5)*13: break
            text+='\n\n'+pool[(i+j)%len(pool)]
        assert 41<=len(text.split())<=139
        entries.append(dict(id=f'medium-{i:02}',text=text))
    batch('medium','ibm',entries,['O2x'])
    folder=results/'medium/ibm'
    rows=[json.loads(file.read_text()) for file in sorted(folder.glob('medium-*.json'))]
    assert len(rows)==len(entries)
    report=dict(method='Fictional development concatenations for timing only',metrics=resources(rows,entries),
                syntax_count=sum(r['ok'] for r in rows),sessions=sessions(folder,rows))
    (destination/'medium.json').write_text(json.dumps(report,indent=2)+'\n')
    print(report['metrics']['medium_warm_ms'])
if __name__=='__main__':
    with exclusive(): main()
