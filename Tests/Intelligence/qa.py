"""Export allow-listed numeric QA metrics and pass flags, never raw logs."""
import json, re
from pathlib import Path
from report import base, root, here, destination

def main():
    logs=base/'logs'
    report={}
    scans=[]
    specimens=[row['text'] for path in (here/'Corpus').glob('*.json') for row in json.loads(path.read_text())]
    specimens.extend(['Remind me tomorrow at 5 PM to call Maya. Make that 4 PM instead.',
                      'I finally sent the first set of sketches to the printer.',
                      'Remind me tomorrow at eleven AM to send Maya the draft.'])
    for label in ('automatic','retry','pictures','launch','moodLoad','load','memory','reduced'):
        log=logs/(label+'.log')
        folder=next(Path(line[10:]) for line in log.read_text().splitlines() if line.startswith('QA output '))
        assert folder.parent==root/'.build' and folder.name.startswith('acceptance.') and not folder.is_symlink()
        scans.append(folder/'runtime.log')
        metrics=[]
        for path in sorted(folder.glob('*-[0-9]*.json')):
            if path.stem.endswith('-profile'): continue
            source=json.loads(path.read_text())
            assert source['result']=='passed'
            record={'phase':path.name.split('-')[0]}
            for k,v in source.items():
                if 'authorization' not in k and re.fullmatch(r'(\d+(\.\d+)?|true|false|passed|processing,done)',str(v)):
                    record[k]=v
            metrics.append(record)
        assert metrics
        report[label]=metrics
    scans.extend(logs.glob('*.log'))
    hits=0
    for log in scans:
        content=log.read_text(errors='replace').casefold()
        hits+=sum(s.casefold() in content for s in specimens)
    report['log_screen']={'files':len(scans),'full_fixture_occurrences':hits,
                          'limitation':'Exact case-insensitive substrings only. Excludes partial text, OS-wide diagnostics, predictions and ASR fixtures.'}
    print('screened',len(scans),'files, matches',hits)
    (destination/'native.json').write_text(json.dumps(report,indent=2,sort_keys=True)+'\n')
    assert hits==0
if __name__=='__main__': main()
