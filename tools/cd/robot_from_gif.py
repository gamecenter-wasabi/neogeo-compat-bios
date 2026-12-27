"""CD プレーヤーのロボットの動画（GIF）から、BIOS に入れる大きさの絵を作る。絵を替えた時だけ動かす。
使い方：python tools/cd/robot_from_gif.py 動画.gif（neogeo フォルダから。numpy と Pillow が要る）
出来る物：
  player_robot.png … 144×146 ドット（画面の窓の大きさ）の絵を横に並べた物。1 枚目が止まっている時、2 枚目からが踊りの 1 周期。CD は消してある
  player_robot.txt … 1 行に 1 枚ずつ、頭の上の CD の中心の横・縦（ドット）と傾き（度）。CD の絵は make_player.py が描く"""
import pathlib,sys
import numpy as np
from PIL import Image,ImageSequence
W,H=144,146
STILL,FIRST,LAST,STEP=0,36,72,2                 # 止まっている時のコマと、踊りの始め・終わり・間隔。36 コマで同じ姿勢に戻る（コマどうしの差を測った結果）
RX,RY=141,41                                    # 元の絵での CD の半径（ドット。黒い縁まで）
F=np.array([np.array(f.convert('RGBA')) for f in ImageSequence.Iterator(Image.open(sys.argv[1]))]).astype(int)

def grow(m,n=1):
    for _ in range(n):
        q=m.copy();q[1:]|=m[:-1];q[:-1]|=m[1:];q[:,1:]|=m[:,:-1];q[:,:-1]|=m[:,1:];m=q
    return m
def ellipse(f):
    """1 コマから CD の中心と傾きを測る。鮮やかな色の、いちばん上のまとまりを CD とみなす。"""
    g=f[::2,::2];r=g[...,:3];mx,mn=r.max(-1),r.min(-1);m=(g[...,3]>127)&((mx-mn)/np.maximum(mx,1)>.5)&(mx>110)
    core=~grow(~m,2);y,x=np.nonzero(core);k=np.argmin(y);c=np.zeros(m.shape,bool);c[y[k],x[k]]=1    # 細かい点から始めないように、太い所だけから選ぶ
    near=grow(m)
    while 1:                                    # つながる所を広げる
        n=grow(c,2)&near
        if (n==c).all(): break
        c=n
    y,x=np.nonzero(c&m);h=np.zeros(m.shape,bool)
    for i in np.unique(x): q=y[x==i];h[q.min():q.max()+1,i]=1       # 色の薄い扇形の穴を、縦に埋める
    y,x=np.nonzero(h);v=np.linalg.eigh(np.cov(x,y))[1][:,1]
    return 2*x.mean()+.5,2*y.mean()+.5,(np.degrees(np.arctan2(v[1],v[0]))+90)%180-90
def inside(e,add):
    """CD の楕円を add ドット広げた範囲。"""
    y,x=np.mgrid[0:F.shape[1],0:F.shape[2]];t=np.radians(e[2]);x=x-e[0];y=y-e[1]
    return ((x*np.cos(t)+y*np.sin(t))/(RX+add))**2+((y*np.cos(t)-x*np.sin(t))/(RY+add))**2<=1

def fit(f,e):
    """測った楕円を、絵の輪郭（透明との境目）にいちばんよく合う位置と傾きへ直す。首より上の、輪郭と楕円の食い違うドットの数を最小にする。"""
    on=f[::2,::2,3]>127;y,x=np.mgrid[0:on.shape[0],0:on.shape[1]]*2.0
    def miss(c):
        t=np.radians(c[2]);u=(x-c[0])*np.cos(t)+(y-c[1])*np.sin(t);v=(y-c[1])*np.cos(t)-(x-c[0])*np.sin(t)
        d=(u/RX)**2+(v/RY)**2<=1;area=(v<RY+4)&((v<0)|(abs(u)>45));return ((on!=d)&area).sum()      # 真ん中の下は首と頭なので見ない
    c=list(e);b=miss(c)
    for step in(6,3,1.5,.7,.3):
        while 1:
            n=min(([c[0]+i*step,c[1]+j*step,c[2]+k*step] for i in(-1,0,1) for j in(-1,0,1) for k in(-1,0,1)),key=miss)
            if miss(n)>=b: break
            c,b=n,miss(n)
    return c,b
def body(m):
    """体（いちばん大きいまとまり）につながる所だけを残す。離れて残った CD の縁を消す。"""
    c=np.zeros(m.shape,bool);y,x=np.nonzero(m);i=np.argmin(abs(y-np.median(y))+abs(x-np.median(x)));c[y[i],x[i]]=1
    while 1:
        n=grow(c)&m
        if (n==c).all(): return c
        c=n

use=[STILL]+list(range(FIRST,LAST,STEP));E=[]
for i in use: e,b=fit(F[i],ellipse(F[i]));E.append(e);print('コマ',i,'合わないドット',b)
on=[(F[i][...,3]>127)|inside(e,0) for i,e in zip(use,E)];a=np.logical_or.reduce(on);y,x=np.nonzero(a)
k=min((W-2)/(x.max()+1-x.min()),(H-2)/(y.max()+1-y.min()));ox=(x.min()+x.max()+1)/2-W/2/k;oy=y.max()+1-(H-1)/k    # 全部のコマが入る倍率と位置
S=Image.new('RGBA',(W*len(use),H));T='# CD の中心の横・縦（ドット）と傾き（度）。robot_from_gif.py が書いた。'+f'半径は {RX*k:.1f}×{RY*k:.1f}\n'
for n,(i,e) in enumerate(zip(use,E)):
    f=F[i].copy();r=f[...,:3];white=(r.min(-1)>150)&(r.max(-1)-r.min(-1)<30)
    f[white&grow(f[...,3]<128,3)]=0             # 切り抜いた時に輪郭に残った白い縁を消す。透明な所から 3 ドット以内の、白か明るい灰色だけ
    f[inside(e,5)]=0;f[...,3]=np.where(f[...,3]>127,255,0);f[f[...,3]==0]=0
    p=Image.fromarray(f.astype(np.uint8)).convert('RGBa').resize((W,H),Image.BOX,box=(ox,oy,ox+W/k,oy+H/k)).convert('RGBA')
    q=np.array(p);q[...,3]=np.where(q[...,3]>110,255,0);q[~body(q[...,3]>0)]=0;q[q[...,3]==0]=0
    S.paste(Image.fromarray(q),(n*W,0));T+=f'{(e[0]-ox)*k:.1f} {(e[1]-oy)*k:.1f} {e[2]:.1f}\n'
h=pathlib.Path(__file__);S.save(h.with_name('player_robot.png'),optimize=True);h.with_name('player_robot.txt').write_text(T,encoding='utf-8',newline='\n')
print('倍率',round(k,3));print(T)
