"""CD 版の起動画面の音（ユーザーが選んだ案 J）を作り、splash_sound.dat に書く。splash.s が読み込む。
使い方：python tools/cd/make_splash_sound.py [確認用の WAV の出力先のフォルダ]（numpy が要る。1 分ほどかかる）
音は全部ここの計算で作る。録音した素材や、本物の BIOS の音は使わない。
流れ：低い地鳴り → CD が左右へ横切る音 → せり上がる風 → 正面に来た所で澄んだ和音（ニ長調に 9 度を足した物）が長く伸びる → 飛び去る。
時刻は、絵の動きの表（make_splash.py の path()）のフレームの番号から決める。
出来る物：左の音、右の音の順に、YM2610 の ADPCM-A の形（18518Hz、1 音 4 ビット）で並べた物。長さは同じで、256 バイトの倍数。"""
import sys,wave,pathlib,multiprocessing
import numpy as np
R=pathlib.Path(__file__).resolve().parents[2]
SR=44100;FPS=10000/169                          # 計算に使う標本化周波数と、画面の書き換え周波数（MAME の記録から測った値）
RATE=8000000/432                                # ADPCM-A の標本化周波数（音源のクロック 8MHz から決まる）
SKIP,LEN=20,901                                 # splash.s の SP_SKIP・SP_LEN と同じ。飛ばすフレームの分だけ、音の頭も切る
T=lambda f:f/FPS                                # フレームの番号 → 秒
END=16.0;N=int(END*SR);t=np.arange(N)/SR
HIT,EXIT=T(450),T(840)                          # 正面に来る時刻と、飛び去り始める時刻
P=2*np.pi;rng=np.random.default_rng(7)
def hz(s): return 440*2**(({'C':0,'D':2,'E':4,'F':5,'G':7,'A':9,'B':11}[s[0]]+('#' in s)+12*(int(s[-1])+1)-69)/12)     # 'F#5' のような音名 → 周波数
def ramp(x,a,b): return np.clip((x-a)/(b-a),0,1)
def smooth(x): return x*x*(3-2*x)
def bump(u,w): return np.exp(-(u/w)**2)         # 山の形（中心から w 秒で約 1/3 になる）

# ---- 音の部品 ----
def noise(gain):
    """雑音に、時刻ごとに変わる周波数の形を付ける。gain(秒, 周波数の配列) が、その時刻の強さを返す。"""
    W,H=2048,512;x=rng.standard_normal(N+W*2);o=np.zeros(N+W*2);w=np.hanning(W);f=np.fft.rfftfreq(W,1/SR)
    for i in range(0,N+W,H): o[i:i+W]+=np.fft.irfft(np.fft.rfft(x[i:i+W]*w)*gain((i+W/2-W)/SR,f))*w
    return o[W:W+N]/1.5
def band(f,c,q): return np.exp(-(np.log2(np.maximum(f,20)/c)*q)**2)     # 中心 c の山。q が大きいほど細い
def pan(x,p):                                   # p は -1（左）〜 1（右）。左右の音量を振り分ける
    a=(np.asarray(p)+1)*np.pi/4;return np.stack([x*np.cos(a),x*np.sin(a)])
def reverb(x,sec,mix):
    """ホールの響き。だんだん消える雑音を畳み込む。"""
    n=int(sec*SR);o=[]
    for c in range(2):
        ir=np.random.default_rng(11+c).standard_normal(n)*np.exp(-6*np.arange(n)/n);ir=np.convolve(ir,np.ones(6)/6,'same');ir/=np.sqrt((ir**2).sum())
        L=N+n;o.append(np.fft.irfft(np.fft.rfft(x[c],L)*np.fft.rfft(ir,L),L)[:N])
    return x+mix*np.array(o)

# ---- 効果音 ----
def rumble(vol):
    """低い地鳴り。最初から鳴り、正面に来る所で消える。小さなスピーカーでも少し聞こえるよう 100〜200Hz も薄く足す。"""
    e=smooth(ramp(t,.15,.7))*(1-smooth(ramp(t,HIT-.5,HIT+.6)))
    return pan(noise(lambda s,f:band(f,46,1.6)*3+band(f,95,1.8)*.8+band(f,170,1.5)*.18)*e*vol,0)
def passby(a,b,p0,p1,vol,c0,tone=0):
    """CD が横切る音。a〜b 秒の間に p0 から p1 へ動く。近づくと高く、離れると低い（ドップラー効果）。tone は金属的なうなりの強さ。"""
    m=(a+b)/2;w=(b-a)/2;shape=lambda s:np.where(s<m,bump(s-m,w*.75),bump(s-m,w*1.15))
    x=noise(lambda s,f:shape(s)*(band(f,c0*2**(-1.1*np.tanh((s-m)/(w*.5))),.75)*1.6+band(f,c0*.3,1)*.8))*vol
    if tone:                                    # わずかにずれた 3 つの波で、うなりを作る
        ph=P*np.cumsum(c0*.55*2**(-.9*np.tanh((t-m)/(w*.45))))/SR
        x+=sum(np.sin(ph*r+1.2*np.sin(ph*r*2.01)) for r in(1,1.007,1.503))/3*shape(t)*tone
    return pan(x,p0+(p1-p0)*smooth(ramp(t,a,b)))
def riser(vol):
    """CD が正面へ飛んでくる間、風の音がせり上がり、正面に来た所でふっと消える。"""
    a=T(290)
    def g(s,f):
        k=np.clip((s-a)/(HIT-a),0,1);cut=np.exp(-max(0,s-HIT)/.13)
        return 0*f if s<a else k**2.2*cut*(band(f,300*2**(3.2*k),.7)*1.5+band(f,160,1)*.7)
    return pan(noise(g)*vol,0)
def flyoff(vol):
    """左下へ飛び去る音。高い音から低い音へ下がりながら左へ動く。"""
    m=EXIT+.33
    x=noise(lambda s,f:bump(s-m,.30 if s<m else .34)*(band(f,1900*2**(-2.3*np.clip((s-EXIT)/.9,0,1)),.8)*1.5+band(f,140,1)*.6))
    return pan(x*vol,-.85*smooth(ramp(t,EXIT,EXIT+.6)))
def flame(vol):
    """正面で燃えている間の、ごく小さい炎の音。"""
    return pan(noise(lambda s,f:band(f,110,1)*1.2+band(f,420,1)*.2)*smooth(ramp(t,HIT,HIT+.8))*(1-smooth(ramp(t,EXIT-.3,EXIT+.3)))*vol,0)

# ---- 楽器。f＝周波数、u＝鳴り始めからの秒、d＝長さ ----
def vib(f,u,dep,rate): return P*f*u+dep*f/rate*(1-np.cos(P*rate*u))*ramp(u,.18,.4)       # 音の高さを細かく揺らす
def glass(f,u,d):                               # 澄んだ持続音：ガラスのような上の倍音を薄く重ねる
    e=smooth(ramp(u,0,.35))*(.55+.45*np.exp(-u/2.2))*np.where(u>d,np.exp(-(u-d)/.6),1);o=0
    for dt in(.9985,1.0015): p=vib(f*dt,u,.0015,4.2);o=o+np.sin(p+.55*np.sin(2*p)*np.exp(-u/1.5))+.22*np.sin(3*p)+.10*np.sin(5.005*p)
    return o*e*.5
def choir(f,u,d):                               # 合唱に近い音：「アー」の山（700・1100Hz 付近）を強める
    e=smooth(ramp(u,0,.55))*np.where(u>d,np.exp(-(u-d)/.5),1);o=0
    for dt in(.994,1,1.006):
        p=vib(f*dt,u,.005,5.1)
        for k in range(1,14):
            q=f*k
            if q<6000: o=o+np.sin(k*p+k*k*dt)*(.10/k+np.exp(-((q-700)/260)**2)*.5+np.exp(-((q-1120)/260)**2)*.35+np.exp(-((q-2600)/500)**2)*.12)
    return o*e*.35
def horn(f,u,d):                                # 低い金管風：ゆっくり明るくなる
    e=smooth(ramp(u,0,.30))*(.7+.3*np.exp(-u/1.5))*np.where(u>d,np.exp(-(u-d)/.5),1);p=vib(f,u,.003,5.6);return np.sin(p+1.7*e*np.sin(p)+.4*np.sin(p*2.003))*e
def spark(f,u,d): return (np.sin(P*f*u+.8*np.exp(-u/.15)*np.sin(P*f*2.76*u))+.3*np.sin(P*f*2.76*u)*np.exp(-u/.2))*np.exp(-u/.55)*np.minimum(1,u/.003)

def add(x,inst,at,dur,note,vol,p,tail):         # x に 1 つの音符を足す。at・dur・tail は秒
    i=int(at*SR);n=min(N-i,int((dur+tail)*SR));x[:,i:i+n]+=pan(inst(hz(note),np.arange(n)/SR,dur)*vol,p)
def chord(x,inst,at,end,notes,vol,wide,tail):   # 和音。音を左右に交互に広げる
    q=notes.split()
    for k,n in enumerate(q): add(x,inst,at,end-at,n,vol,wide*(2*k/max(1,len(q)-1)-1)*(-1)**k,tail)
def build():
    """案 J の全体。音量は、和音が伸びている間の平均の強さが −19dB になるようにそろえる。左右 2 列の配列を返す。"""
    x=np.zeros((2,N))
    chord(x,glass,HIT-.05,EXIT+.1,'D4 A4 D5 E5 F#5 A5',.10,.6,1.6)
    chord(x,horn,HIT-.05,EXIT,'D2 A2 D3 A3',.060,.35,1.0);chord(x,choir,HIT+.6,EXIT,'D4 A4',.035,.5,1.0)
    for k,n in enumerate('A6 E7 D7'.split()): add(x,spark,EXIT-2.6+k*.07,.5,n,.035*(1-.09*k),.7*(-1)**k,1.8)     # きらめき
    u=np.maximum(t-HIT,0);sub=(t>=HIT)*np.sin(P*(41*u+3*(1-np.exp(-u/.12))))*np.exp(-u/.9)*np.minimum(1,u/.02)*.15   # 低く沈む余韻
    r=1.15
    fx=rumble(.80*r)+passby(T(30)-.25,T(130)+.35,.85,-.85,.15,1300)+passby(T(160)-.2,T(270)+.4,-.85,.85,.22,1000,.13)+riser(.50)+flyoff(.30)
    x=fx+pan(sub,0)+reverb(x,2.0,.53)+flame(.07)
    x=x*(1-smooth(ramp(t,T(880),T(LEN))))       # 星が止まる時刻までに消す
    x=x/np.sqrt((x[:,int(HIT*SR):int(EXIT*SR)]**2).mean())*10**(-19/20)
    return np.where(np.abs(x)>.6,np.sign(x)*(.6+.36*np.tanh((np.abs(x)-.6)/.36)),x)       # 音割れを防ぐ

# ---- ADPCM-A への変換 ----
STEP=[int(16*1.1**i) for i in range(49)]        # 公開資料にある刻みの表。1 段で 1.1 倍
MOVE=(-1,-1,-1,-1,2,5,7,9)
def resample(x):
    """RATE に直す。前後 32 個ずつの標本から、窓を付けた sinc で求める。"""
    n=int((LEN-SKIP)/FPS*RATE);p=T(SKIP)*SR+np.arange(n)*SR/RATE;i=np.floor(p).astype(int);o=np.zeros(n);c=RATE/SR*.96
    for k in range(-39,41):
        d=p-(i+k);o+=x[np.clip(i+k,0,N-1)]*np.sinc(d*c)*c*(.5+.5*np.cos(np.pi*np.clip(d/40,-1,1)))
    return o
def encode(s):
    """12 ビットの波形 s を 4 ビットずつに直す。間違いの 2 乗の合計が小さい道を 6 本残しながら進める（先の音まで考えて選ぶため）。"""
    paths={(0,0):(0.0,None)}
    for v in s:
        new={}
        for (a,i),(e,h) in paths.items():
            st=STEP[i];k=int(abs(v-a)*4/st)
            for m in {min(7,max(0,k-1)),min(7,k),min(7,k+1)}:       # 目標の前後の値だけを試す
                for g in(0,8):
                    q=a+(-1 if g else 1)*((2*m+1)*st>>3)
                    if -2048<=q<2048:
                        j=(q,min(48,max(0,i+MOVE[m])));c=e+(v-q)**2
                        if j not in new or c<new[j][0]: new[j]=(c,(h,m|g))
        paths=dict(sorted(new.items(),key=lambda z:z[1][0])[:6])
    h=min(paths.values(),key=lambda z:z[0])[1];o=[]
    while h: h,m=h;o.append(m)
    o.reverse();return o
def decode(o):
    a=i=0;r=[]
    for m in o: d=(2*(m&7)+1)*STEP[i]>>3;a+=-d if m&8 else d;i=min(48,max(0,i+MOVE[m&7]));r.append(a)
    return np.array(r)
if __name__=='__main__':
    x=build();y=np.stack([resample(c) for c in x]);top=np.abs(y).max();s=np.round(y/top*2000)
    s=np.pad(s,((0,0),(0,-s.shape[1]%512)))     # 256 バイト＝512 標本の倍数にそろえる
    with multiprocessing.Pool(2) as p: c=p.map(encode,list(s))
    (R/'splash_sound.dat').write_bytes(b''.join(bytes(a<<4|b for a,b in zip(q[::2],q[1::2])) for q in c))
    for n,q,v in zip('左右',c,s): e=decode(q)-v;print(n,len(q)//2,'バイト。元との差 −%.1fdB'%(10*np.log10((v**2).mean()/(e**2).mean())))
    print('最大の振幅 %.3f'%top)
    if len(sys.argv)>1:
        for n,r,z in(('J',SR,x),('J_adpcm',round(RATE),np.stack([decode(q) for q in c])/2000*top)):
            with wave.open(sys.argv[1]+f'/{n}.wav','wb') as w: w.setnchannels(2);w.setsampwidth(2);w.setframerate(r);w.writeframes((z.T*32767).astype('<i2').tobytes())
