"""Dictation stress check. Fictional scripted speech only, same Whisper model."""
import json, re, subprocess, sys
from runner import here, root, base, exclusive, digest, write
from report import destination

def alignment(source,heard):
    def words(s): return re.findall(r"\w+",s.casefold())
    a,b=words(source),words(heard)
    row=list(range(len(b)+1))
    for i,word in enumerate(a):
        prev,row=row,[i+1]
        for j,other in enumerate(b):
            row.append(min(prev[j]+(word!=other),row[-1]+1,prev[j+1]+1))
    return {'errors':row[-1],'reference_words':len(a),'wer':row[-1]/len(a)}

def main():
    folder=base/'speech'
    folder.mkdir(exist_ok=True)
    pin=root/'.local/models/ggml-base.bin'
    binary=root/'.local/whisper-cli'
    source=json.loads((here/'Corpus/development.json').read_text())
    cases=[]
    transcript=[]
    scoring={}
    policy='(version 1)(allow default)(deny network*)'
    for i in [3,6,12,13,19,23]:
        e=source[i]
        uid=e['id']
        fixture=folder/uid
        wav=fixture.with_suffix('.wav')
        aiff=fixture.with_suffix('.aiff')
        text=fixture.with_suffix('.txt')
        stamp=fixture.with_suffix('.json')
        key=digest(e['text'].encode()+binary.read_bytes()+pin.read_bytes()+b'Samantha/auto')
        if stamp.exists():
            assert json.loads(stamp.read_text())['key']==key and text.exists()
        else:
            if not aiff.exists():
                subprocess.run(['/usr/bin/say','-v','Samantha','-o',aiff,e['text']],check=True)
            if not wav.exists():
                subprocess.run(['ffmpeg','-n','-hide_banner','-loglevel','error','-i',aiff,'-ar','16000','-ac','1',wav],check=True)
            subprocess.run(['/usr/bin/sandbox-exec','-p',policy,binary,'-m',pin,'-f',wav,'-l','auto',
                            '-otxt','-of',fixture,'-np'],check=True,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
            assert text.exists()
            write(stamp,{'key':key})
        heard=' '.join(text.read_text().split())
        scoring[uid]=dict(language=e['language'],**alignment(e['text'],heard))
        cases.append(dict(e,kind='shortVoice'))
        transcript.append(dict(e,kind='shortVoice',id='asr-'+uid,text=heard))
    for lang in ('en','hi-Latn'):
        rows=[v for v in scoring.values() if v['language']==lang]
        scoring[lang]=dict(language=lang,errors=sum(v['errors'] for v in rows),
                           reference_words=sum(v['reference_words'] for v in rows))
    destination.mkdir(exist_ok=True,parents=True)
    for path,rows in [(here/'Corpus/speech.json',transcript),(here/'Corpus/script.json',cases),
                      (destination/'wer.json',scoring)]:
        path.write_text(json.dumps(rows,indent=2,ensure_ascii=False)+'\n')
    print(scoring['en'],scoring['hi-Latn'])
if __name__=='__main__':
    with exclusive(): main()
