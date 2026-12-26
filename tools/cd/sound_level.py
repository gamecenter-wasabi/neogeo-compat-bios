"""ゲームの音が鳴っているかを、2 つの版で比べる。操作（play.lua）をしながら音を録り、5 秒ごとの強さ（dB）を出す。
使い方：sound_level.py 前の版 新しい版 秒数 [番号…]   結果は trace/音_新しい版.tsv。録音は大きいので、強さを測ったら消す。
無音は −99。片方だけが無音の区間が 3 つ以上ある物と、起動の音の区間（0〜20 秒）を除いた最大の差が 6dB を超える物に印を付ける。"""
import sys,os,subprocess,shutil,wave,concurrent.futures as cf
import numpy as np
from common import W,TRACE,MAME,DISCS,disc_numbers,folder_name
HERE=os.path.dirname(os.path.abspath(__file__)).replace('\\','/')
def run(k):
    v,i=k;p=TRACE/'wav'/v/f'{i:02d}'
    if p.exists(): shutil.rmtree(p)
    p.mkdir(parents=True)
    a=[MAME,'neocdz','-cdrm',DISCS[i-1],'-rompath',str(W/'bios'/v),'-noreadconfig','-nowriteconfig','-noplugins','-window','-video','none','-sound','none','-wavwrite','o.wav','-samplerate','24000',
       '-skip_gameinfo','-nothrottle','-seconds_to_run',t,'-autoboot_delay','0','-autoboot_script',HERE+'/play.lua']
    for q in('cfg','nvram','state','snapshot','diff','input','comment'): a+=[f'-{q}_directory',q]
    with open(p/'out.txt','w') as f: r=subprocess.run(a,cwd=p,stdout=f,stderr=f,timeout=400,env=dict(os.environ,NEOGEO_CD_TOOLS=HERE)).returncode
    with wave.open(str(p/'o.wav')) as w: x=np.frombuffer(w.readframes(w.getnframes()),'<i2').reshape(-1,w.getnchannels())/32768;n=w.getframerate()*5
    shutil.rmtree(p)
    return k,r,[max(-99,round(10*np.log10((x[s:s+n]**2).mean()+1e-10))) for s in range(0,len(x)-n//2,n)]
if __name__=='__main__':
    a,b,t=sys.argv[1:4];folder_name(a);folder_name(b);ids=disc_numbers(sys.argv[4:])
    with cf.ThreadPoolExecutor(int(os.environ.get('JOBS','6'))) as e: r={k:(c,l) for k,c,l in e.map(run,[(v,i) for i in ids for v in(a,b)])}
    with open(TRACE/f'音_{b}.tsv','w',encoding='utf-8') as f:
        for i in ids:
            x,y=r[a,i][1],r[b,i][1];s=sum((p<-80)!=(q<-80) for p,q in zip(x[4:],y[4:]));d=abs(max(x[4:])-max(y[4:]))
            f.write(f"{i:02d}\t{'確認' if s>=3 or d>6 or r[b,i][0] else '同じ'}\t{r[a,i][0]},{r[b,i][0]}\t{x}\t{y}\n")
    print(open(TRACE/f'音_{b}.tsv',encoding='utf-8').read())
