"""Readable summaries generated only from sanitized aggregate files."""
from pathlib import Path
import json, statistics
from report import destination,distribution

def pct(x):
    return f"{100*x:.1f}%" if x is not None else "—"

def interval(x):
    return f"{x[0]}/{x[1]} · {pct(x[2])} ({pct(x[3][0])}–{pct(x[3][1])})" if x[1] else "—"

def n(x):
    return f"{x['matched']}/{x['predicted']}/{x['expected']}"

def timing(t):
    if not t['n']: return '—'
    return f"{t['p95']:.0f} ({t['n']})"

def main():
    doc=[]
    put=doc.append
    put("# Paired fictional results · Lab 3.2B.2")
    put("\n[Protocol, models and caveats](protocol.md) · [Blinded review](review.md) · [Delivery](../../milestone-3.2b.2.md)")
    put("\nExtraction cells show **matched / predicted / expected**. Alerts require exact due time. Unsupported counts include any unmatched notification. Reading cells show **usable / same words / lexical risk / closer / farther**. The last four counts use usable readings only. Evidence cells show exact fragments over proposed fragments. Blank precision is undefined. Intervals are Wilson 95%. JSON files retain intervals and counts by language and medium. Reference proximity is a proxy for readability.")
    for stage,title in [('pilot','Pilot'),('examples','Prompt examples'),('validate','Validation'),('script','Speech scripts'),('speech','Whisper transcripts'),('final','Untouched evaluation')]:
        docfile=destination/(stage+'.json')
        data=json.loads(docfile.read_text())
        put(f"\n## {title} · [{data['n']} of {data['split_size']} entries]({stage}.json)")
        runs=data['runs']
        for lang,label in [('all','Both languages'),('en','English'),('hi-Latn','Romanized Hinglish')]:
            count=runs['native'][lang]['selection_coverage'][0]
            put(f"\n### {label} · {count}\n")
            put("| Analyzer | Tasks | Dated | Alerts | Unsupported | Moods | Done | Progress | Syntax | Evidence | Reading |")
            put("|---|---|---|---|---|---|---|---|---|---|---|")
            for name,run in runs.items():
                r=run[lang]
                org=r['organization']
                reading='/'.join(str(org[k][0]) for k in ('yield','same_word_sequence','critical_lexical_change_risk','closer_to_reference_than_source','farther_from_reference_than_source'))
                evidence=r['exact_evidence']
                put(f"| {name} | {n(r['tasks'])} | {n(r['dates'])} | {n(r['notifications'])} | {r['notifications']['unsupported_or_incorrect']} | {n(r['moods'])} | {n(r['done'])} | {n(r['progress'])} | {r['structured_output_valid'][0]}/{count} | {evidence[0]}/{evidence[1]} | {reading} |")
            if stage=='final':
                put("\n| Analyzer | Measure | Precision | Recall |\n|---|---|---|---|")
                for name,run in runs.items():
                    if name.endswith(('hybrid','selective')): continue
                    for k in ('tasks','dates','notifications','moods','done','progress'):
                        m=run[lang][k]
                        put(f"| {name} | {k} | {interval(m['precision'])} | {interval(m['recall'])} |")
        if stage in ('script','speech'): continue
        put("\n### Reading by input\n")
        put("| Analyzer | Medium | Valid | Source unchanged | Same words | Critical risk | Any reference | Closer | Farther |\n|---|---|---|---|---|---|---|---|---|")
        for name,run in runs.items():
            for kind,r in run['all']['organization']['by_kind'].items():
                if not r['yield'][1]: continue
                cells=' | '.join(str(r[k][0]) for k in ('exact_source_reading','same_word_sequence','critical_lexical_change_risk','exact_any_reference','closer_to_reference_than_source','farther_from_reference_than_source'))
                put(f"| {name} | {kind} | {r['yield'][0]}/{r['yield'][1]} | {cells} |")
        put("\n### Processing time\n")
        put("Model times in ms. Warm columns give p95 with sample counts. Throughput is aggregate tokens per second. Native and replay rows show median / p95 ms for the entire stage. Replay includes only selected model calls and excludes startup. No replay was used to trigger actions.\n")
        put("| Analyzer | Short | Medium | Long | First token p95 | Prompt | Decode | Native or replay | Calls | Reading changes vs native |\n|---|---|---|---|---|---|---|---|---|---|")
        for name,run in runs.items():
            m=run['metrics']
            if 'native_ms' in m or 'replay_total_ms' in m:
                t=m.get('native_ms',m.get('replay_total_ms'))
                put(f"| {name} | | | | | | | {t['median']} / {t['p95']} | {m.get('calls',0)} | {m.get('reading_changes','')} |")
            else:
                put(f"| {name} | {timing(m['short_warm_ms'])} | {timing(m['medium_warm_ms'])} | {timing(m['long_warm_ms'])} | {timing(m['first_ms'])} | {m['prompt_tps']} | {m['generation_tps']} | | | |")
    put("\n## Worker resources\n")
    put("One row per completed process. CPU and task energy include loading and teardown. Energy is a kernel estimate. Memory uses decimal MB. Exit reclaims the remaining process mappings. The battery reflects the entire computer.\n")
    put("| Stage | Model | Ready ms | Peak RSS | Peak footprint | RSS after free | CPU s | Estimated J | Battery | Pressure | Swap used |\n|---|---|---|---|---|---|---|---|---|---|---|")
    for stage in ['pilot','examples','validate','script','speech','final']:
        data=json.loads((destination/(stage+'.json')).read_text())
        for name,sessions in data['sessions'].items():
            for session in sessions:
                u=session['unload']['usage']
                b,a=session['before'],session['after']
                put(f"| {stage} | {name} | {session['process_ms']:.1f} | {u['max_rss']/1e6:.1f} | {u['max_physical']/1e6:.1f} | {u['rss']/1e6:.1f} | {u['cpu_ms']/1e3:.1f} | {u['energy_nj']/1e9:.1f} | {b['battery']} → {a['battery']} | {b['pressure']} → {a['pressure']} | {b['swap_used']} → {a['swap_used']} |")
    lifecycle=json.loads((destination/'lifecycle-ibm.json').read_text())
    put("\n### Granite unloading\n")
    put(f"[Probe](lifecycle-ibm.json) · Cold process to ready p95 across six starts including failure probes was {distribution(r['load_to_ready_ms'] for r in lifecycle.values())['p95']} ms. Cancel to exit took {lifecycle['cancel']['cancel_ms']:.1f} ms.\n")
    put("| Hold seconds | Ready ms | Process ms | Idle CPU ms | Estimated idle J | RSS held MB | RSS after free MB | Exit ms |\n|---|---|---|---|---|---|---|---|")
    for wait in ('0','15','30','60'):
        row=lifecycle[wait]
        a,b=row['process']['usage'],row['idle_end']
        put(f"| {wait} | {row['load_to_ready_ms']:.1f} | {row['process']['elapsed_ms']:.1f} | {b['cpu_ms']-a['cpu_ms']:.2f} | {(b['energy_nj']-a['energy_nj'])/1e9:.4f} | {b['rss']/1e6:.1f} | {row['unload']['usage']['rss']/1e6:.1f} | {row['quit_ms']:.1f} |")
    (destination/'results.md').write_text('\n'.join(doc)+'\n')
if __name__=='__main__': main()
