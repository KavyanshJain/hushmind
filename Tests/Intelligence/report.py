"""Aggregate only fictional runs. Never publish machine paths or raw diagnostics."""
import json, math, statistics, subprocess, sys
from runner import here, root, results, base, write, digest
from score import evaluate

destination = root/'docs/benchmarks/3.2b.2'

def distribution(values):
    values=sorted(values)
    if not values: return {'n':0}
    return dict(n=len(values),median=round(statistics.median(values),3),
                p95=round(values[math.ceil(.95*len(values))-1],3),maximum=round(max(values),3))

def rates(row):
    return {k:[row[k]['matched'],row[k]['predicted'],row[k]['expected']]
            for k in ('tasks','moods','done','progress','dates','notifications')}

def print_row(name,row):
    org=row['organization']
    print(name,*('/'.join(map(str,t)) for t in rates(row).values()),'syntax refs usable same risk better worse',
          *(r['numerator'] for r in [row['structured_output_valid'],row['exact_evidence'],org['yield'],
                                    org['same_word_sequence'],org['critical_lexical_change_risk'],
                                    org['closer_to_reference_than_source'],org['farther_from_reference_than_source']]))
def native(corpus,target,*args):
    command=base/'runtime'/('frozen' if target.stem=='frozen' else 'native')
    out=json.loads(subprocess.check_output([command,corpus,*args]))
    write(target,out)
    return out

def resources(rows,entries):
    sizes={e['id']:len(e['text'].split()) for e in entries}
    warm=[x for x in rows if not x['cold']]
    stats={k:distribution(x[k] for x in rows) for k in
           ('input_tokens','output_tokens','first_ms','prefill_ms','elapsed_ms','roundtrip_ms')}
    for label,lo,hi in [('short',0,40),('medium',41,139),('long',140,100000)]:
        stats[label+'_warm_ms']=distribution(x['roundtrip_ms'] for x in warm if lo<=sizes[x['id']]<=hi)
    stats.update(prompt_tps=round(sum(x['input_tokens'] for x in rows)*1000/sum(x['prefill_ms'] for x in rows),2),
                 generation_tps=round(sum(x['output_tokens'] for x in rows)*1000/sum(x['elapsed_ms']-x['first_ms'] for x in rows),2))
    return stats

def sessions(folder,rows):
    data=[]
    for path in sorted(folder.glob('session-*.json')):
        meta=json.loads(path.read_text())
        if 'unload' not in meta: continue
        # Host observations are endpoints only, not per-process attribution.
        summary={k:meta[k] for k in ('load','process_ms','unload')}
        for k in ('before','after'):
            snap=meta[k]
            summary[k]={'thermal_level':snap.get('thermal_level'),'pressure':snap['pressure'],'battery':snap['battery'],
                        'swap_used':snap['swap'].split('used =')[-1].split('free')[0].strip(),
                        'no_thermal_warning_reported':'No thermal warning' in snap['thermal']}
        data.append(summary)
    return data

def compact(value):
    if isinstance(value,dict):
        if 'wilson95' in value:
            return [value['numerator'],value['denominator'],compact(value['rate']),compact(value['wilson95'])]
        return {k:compact(v) for k,v in value.items()}
    if isinstance(value,list): return [compact(v) for v in value]
    if isinstance(value,float): return round(value,5)
    return value

def report(stage,split,specs):
    corpus=here/'Corpus'/(split+'.json')
    cases=json.loads(corpus.read_text())
    folder=results/stage
    folder.mkdir(parents=True,exist_ok=True)
    split_count=len(cases)
    configurations={}
    for spec in specs:
        name,mode=spec.split(':')
        rows=[json.loads(p.read_text()) for p in sorted((folder/name).glob('*-'+mode+'.json'))]
        if not rows: raise ValueError('no predictions '+spec)
        configurations[name+'-'+mode]=rows
    if specs:
        ids={r['id'] for r in next(iter(configurations.values()))}
        assert all(ids=={r['id'] for r in rows} for rows in configurations.values())
        cases=[c for c in cases if c['id'] in ids]
    if stage not in ('pilot','examples') and len(cases) != split_count: raise ValueError("incomplete split")
    subset=folder/'subset.json'
    write(subset,cases)
    output={'split':split,'split_size':split_count,'n':len(cases),'split_sha256':digest(corpus.read_bytes()),
            'ids_sha256':digest(json.dumps(sorted(e['id'] for e in cases)).encode()),
            'rates':'[numerator, denominator, fraction, Wilson 95% interval]',
            'runs':{},'sessions':{}}
    def score(name,rows,metrics):
        scores=evaluate(cases,rows)
        output['limitations']=scores.pop('limitations')
        scores.pop('schema_version')
        print_row(name,scores['all'])
        output['runs'][name]=dict(metrics=metrics,**scores)
    for name in ('frozen','native'):
        rows=native(subset,folder/(name+'.json'))
        score(name,rows,dict(native_ms=distribution(x['native_ms'] for x in rows)))
    for name,rows in configurations.items():
        model=name.split('-')[0]
        output['sessions'][model]=sessions(folder/model,rows)
        raw=folder/(name+'.json')
        write(raw,rows)
        score(name,rows,resources(rows,cases))
        if stage=='pilot': continue
        costs={r['id']:r['roundtrip_ms'] for r in rows}
        for method,args in [('hybrid',[]),('selective',['selective'])]:
            label=name+'-'+method
            replay=native(subset,folder/(label+'.json'),raw,*args)
            score(label,replay,dict(calls=sum(r['selected'] for r in replay),
                  reading_changes=sum(r['changed'] for r in replay),
                  replay_total_ms=distribution(r['native_ms']+(costs[r['id']] if r['selected'] else 0) for r in replay)))
    destination.mkdir(exist_ok=True,parents=True)
    target=destination/(stage+'.json')
    target.write_text(json.dumps(compact(output),ensure_ascii=False,sort_keys=True,separators=(",",":"))+'\n')

if __name__=='__main__':
    report(sys.argv[1],sys.argv[2],sys.argv[3:])
