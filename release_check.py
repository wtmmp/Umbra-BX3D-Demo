"""Check the shipped disk, fixed clock, actual keyboard input and sound output."""
from pathlib import Path
import json
import numpy as np
import tunecheck, music
R=Path(__file__).resolve().parent
E=R/'evidence'
def run(name):
    p=E/name
    def t(f):return np.genfromtxt(p/(f+'.tsv'),names=True)
    v,c=t('frames'),t('runtime')
    assert len(v)==len(c) and np.all(v['time']==c['time'])
    time=v['time']
    lock=c['lock']
    shots=np.flatnonzero((lock==110)&(np.r_[0,lock[:-1]]!=110))
    clear=np.flatnonzero(lock==0)
    recover=[round(float(time[j[0]]-time[i]),3) if len(j:=clear[clear>i]) else None for i in shots]
    unique=len(set(zip(v['x'],v['z'])))
    buf=[int(x.split()[1]) for x in (p/'tones.tsv').read_text().splitlines()]
    ans=dict(frames=len(v),positions=unique,clock_reads=int(max(c['clockreads'])),shots=len(shots),first_recoveries_s=recover[:3],complete_notes_sent=len(buf)//3)
    assert min(c['dt'])>=8 and max(c['dt'])<=200 and ans['clock_reads']==0
    assert unique>60 and len(shots)>=3 and all(0<x<1 for x in recover[:3])
    if name in ('floppyboot','pulsekeys','pulsebusy'):
        for a,b in ((1.3,1.7),(2.7,3),(4.2,4.5)):
            m=(time>=a)&(time<=b)
            assert np.ptp(v['x'][m])+np.ptp(v['z'][m])>20
        assert max(v['lift'])>0 and min(v['demo'])==0 and max(v['demo'][time>8])==1
        assert all(1.65<x<5.7 for x in time[shots[:3]])
    if name=='pulsebusy':assert not buf
    else:assert len(buf)>30
    if name in ('film','pulseauto','extended'):
        assert min(v['demo'])==1 and len(set(v['view']))>=3 and max(v['ripple']) and max(v['lift'])
        assert np.ptp(v['x'][time<1])>100
        score=[list(map(int,x.split('db')[1].split(','))) for x in (R/'build/tune.inc').read_text().splitlines() if 'db' in x]
        commands=sum(([6,p,l] for p,l,d in score if p),[])
        assert buf==(commands*(1+len(buf)//len(commands)))[:len(buf)]
        if name!='extended':
            rows=tunecheck.heard(name)
            hz=music.tones()
            pitches=[hz[x] for x in buf[1:len(buf)//3*3:3]]
            assert abs(len(rows)-len(pitches))<=1
            cents=[abs(1200*np.log2(r[2]/pitch)) for r,pitch in zip(rows,pitches)]
            ans.update(heard=len(rows),peak_pitch_error_cents=round(float(max(cents)),3))
            assert max(cents)<60
    if (p/'verify.json').exists():
        checks=json.loads((p/'verify.json').read_text())
        assert checks['images_with_any_difference']==0
        ans['compared_updates']=checks['images_compared']
    return ans
if __name__=='__main__':
    import sys
    names=sys.argv[1:] or 'pulsekeys pulsebusy pulseauto'.split()
    results={}
    for n in names:
        results[n]=run(n)
        print(n,results[n])
