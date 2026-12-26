"""CD 版の起動画面（炎の尾を引いて飛んでくる CD）の絵を作り、splash_tiles.dat と splash_data.s に書く。cd.s が読み込む。
使い方：python tools/cd/make_splash.py [確認用の絵の出力先.png]（numpy と Pillow が要る）
構図と色は、画像生成 AI で描いた案の絵に合わせた。絵そのものは、ここの計算で一から描いている。
出来る物：
  splash_tiles.dat … 16×16 ドットのスプライトのタイル（1 枚 128 バイト。0 番は空白）を、lz.py で圧縮した物
  splash_data.s … タイルの枚数、色の組、コマごとのタイル番号の表（縦の列ごとに上から下へ）"""
import pathlib,sys
import numpy as np
import lz
R=pathlib.Path(__file__).resolve().parents[2]
SPIN,FIRE=16,8                                  # CD の回転と炎のコマ数
DW,DH=12,9                                      # CD の絵の大きさ（タイル）。中心は絵の真ん中
FW,FH=18,14                                     # 炎の絵の大きさ（タイル）
FX,FY=90,136                                   # 炎の絵の中での、CD の中心の位置（ドット）
TILT=np.radians(25);A,B=88,53                   # CD の楕円の傾き・長い方と短い方の半径（ドット）。案 B の絵から測った比
TAIL=np.radians(33)                             # 炎の尾の向き（右上）

# CD の色。1〜12 は 15 度ずつの扇形の色（半周で一巡）、13〜15 は中央の金属の部分
DISC=[(0,0,128),(0,32,255),(0,96,255),(0,160,255),(0,255,255),(255,255,255),(184,216,255),(255,216,32),(224,144,0),(255,24,16),(64,0,112),(0,16,192),(72,88,152),(144,160,208),(208,220,244)]
# 炎の色。1 から順に、外側の暗い赤から中心の白に近い黄色へ
FLAME=[(96,0,0),(168,0,0),(248,16,0),(255,72,0),(255,128,0),(255,184,0),(255,232,40),(255,250,152)]

def noise(seed,nu,nv,u,v):
    """格子の乱数をなめらかにつないだノイズ（0〜1）。u は nu、v は nv で一巡する。"""
    g=np.random.default_rng(seed).random((nu,nv))
    iu,iv=np.floor(u).astype(int),np.floor(v).astype(int);fu,fv=u-iu,v-iv
    fu,fv=fu*fu*(3-2*fu),fv*fv*(3-2*fv)
    p=lambda a,b:g[(iu+a)%nu,(iv+b)%nv]
    return (p(0,0)*(1-fu)+p(1,0)*fu)*(1-fv)+(p(0,1)*(1-fu)+p(1,1)*fu)*fv

def disc(k):
    """k 番目の回転の CD。色の番号の配列（0＝透明）。"""
    h,w=DH*16,DW*16
    y,x=np.mgrid[0:h,0:w]+0.5;x-=w/2;y-=h/2
    def polar(dy):                              # 画面の位置を、傾いた円盤の上の角度と半径（端＝1）に直す
        yy=y-dy;a=(x*np.cos(TILT)-yy*np.sin(TILT))/A;b=(x*np.sin(TILT)+yy*np.cos(TILT))/B
        return np.hypot(a,b),np.arctan2(b,a)
    r,t=polar(0);r2,_=polar(4)                  # r2 は、4 ドット下にずらした円盤＝側面の厚み
    img=np.zeros((h,w),int)
    img[r2<=1]=13;img[(r2<=1)&(r2>0.975)]=1     # 側面と、下の縁の線
    d=r<=1
    s=np.floor((t/np.pi*180+k*180/SPIN)/15).astype(int)%12
    img[d]=s[d]+1
    img[d&(r>0.965)]=6                          # 白い縁
    img[d&(r>0.94)&(r<=0.965)]=13
    for lo,hi,c in((0.33,0.36,1),(0.30,0.33,15),(0.24,0.30,14),(0.225,0.24,13),(0.165,0.225,15),(0.14,0.165,14)): img[(r>lo)&(r<=hi)]=c
    # 金属の部分の光（回転しても動かない）
    img[(r>0.165)&(r<=0.30)&(np.abs(np.sin(t-0.9))<0.25)&(img==14)]=6
    img[r<=0.14]=1;img[r<=0.12]=0               # 中央の穴（炎と背景が見える）
    return img

def fire(k):
    """k 番目の炎。色の番号の配列（0＝透明）。"""
    h,w=FH*16,FW*16
    y,x=np.mgrid[0:h,0:w]+0.5;x-=FX;y=FY-y
    u=x*np.cos(TAIL)+y*np.sin(TAIL);v=-x*np.sin(TAIL)+y*np.cos(TAIL)    # u＝尾の方向、v＝横
    ph=k/FIRE                                   # 1 周で、ノイズがちょうど 1 周期ぶん尾の方へ流れる
    warp=(noise(3,4,64,u/48-ph*4,v/22+20)-.5)*28            # 炎の筋のうねり
    vv=v+warp*np.clip((u+20)/110,0,1)
    n1=noise(1,4,64,u/60-ph*4,vv/12+30);n2=noise(2,8,64,u/30-ph*8,vv/5.5+30)
    n=n1*.6+n2*.4
    # 炎の輪郭：前は CD の縁に沿い、後ろは細くなる。尾の先ほどノイズの影響を強くして、筋に分ける
    # CD の傾きと尾の向きの差の分、楕円を尾の座標に直して、縁からの距離を求める
    dt=TAIL-TILT;a=(u*np.cos(dt)-v*np.sin(dt))/A;b=(u*np.sin(dt)+v*np.cos(dt))/B
    rim=np.hypot(a,b)
    half=62-14*np.clip(u/190,0,1);q=np.clip((u+30)/205,0,1.3)
    side=1-(np.abs(vv)/half)**2                 # 横の端で 0
    body=side*1.15-q*1.25+(n-.5)*(0.6+2.3*np.clip(q,0,1))+.62-np.clip((40-u)/75,0,9)*1.1-np.clip((u-145)/36,0,9)*.9
    front=(1.09-rim)*5+(n-.5)*1.3+np.clip(u/70,-.7,.5)      # CD のまわりの薄い炎
    front-=np.clip((u-40)/40,0,3)
    e=np.maximum(np.where(side>-.35,body,-1)-np.clip((np.abs(v)-62)/14,0,9),front)
    img=np.zeros((h,w),int)
    for c,th in enumerate((.02,.10,.18,.42,.58,.76,.96,1.2),1): img[e>th]=c
    img[rim<.93]=0                              # CD に隠れる所は描かない（中央の穴から背景が見える。タイルも減る）
    # 絵の端で切れないように、端の 3 ドットは空ける
    img[:2]=0;img[-2:]=0;img[:,:2]=0;img[:,-2:]=0
    return img

STARS=24
STAR=[(255,255,255),(144,192,255),(56,80,176)]  # 星の色：白・水色・暗い青
def star(n):
    """星の絵。0＝点、1＝流れている時の線（炎の尾と同じ右上がり）。"""
    im=np.zeros((16,16),int)
    if n==0: im[7:9,7:9]=1;im[6,7]=im[9,8]=im[8,6]=im[7,9]=2
    else:
        for x in range(16):
            y=int(round(12-x*np.tan(TAIL)));im[y,x]=3 if x<5 else 2 if x<11 else 1
    return im

LEN=901                                         # 起動画面の長さ（垂直帰線の回数）。本物と読み込みの始まりがそろうように決めた値
def path():
    """1 フレームごとの {CD の中心の横, 縦, 縮小率（256＝等倍、0＝出さない）, 左右反転, 星の横の速さ, 縦の速さ（16 分の 1 ドット）}。"""
    sl=np.tan(TAIL);o=[]
    ease=lambda t:t*t*(3-2*t)
    for f in range(LEN):
        x=y=s=fl=0;v=1.0                        # v＝星の速さ
        if 30<=f<130:                           # 遠くを、右上から左下へ横切る
            t=(f-30)/100;s=.20+.10*t;x=350-430*t;y=-14+430*sl*t
        elif 160<=f<270:                        # 少し近くを、左上から右下へ横切る（左右反転）
            t=(f-160)/110;s=.42+.16*t;fl=1;x=-110+560*t;y=-60+560*sl*t
        elif 300<=f<450:                        # 遠くの点から、正面へ飛んでくる
            t=(f-300)/150;z=1+26*(1-t)**2.2;s=1/z;x=140+175*(1-s)*(1-t*t);y=128-110*(1-s)*(1-t*t);v=1+31*ease(t)
        elif 450<=f<LEN-90:                     # 画面の中央で飛び続ける。少しだけ揺れる
            t=f-450;k=min(1,t/60)*min(1,(LEN-90-f)/40);s=1;x=140+k*7*np.sin(t/31);y=128+k*5*np.sin(t/23);v=32
        elif LEN-90<=f<LEN-20:                  # いったん引いて、左下へ飛び去る
            t=(f-(LEN-90))/70;s=1;d=-46*np.sin(np.pi*min(1,t/.45))*(t<.45)*.5+(max(0,t-.42)/.58)**2.2*400;x=140-d;y=128+d*sl*.62;v=32+18*t
        elif f>=LEN-20: v=50*(1-(f-(LEN-20))/20)
        o.append([round(x),round(y),max(1,round(s*256)) if s else 0,fl,round(v*np.cos(TAIL)),-round(v*np.sin(TAIL))])
    return o

def neo(c):
    """RGB を、ネオジオの色の語（各 5 ビット。最下位のビットは上の方にまとめて置く）に直す。"""
    r,g,b=(round(i*31/255) for i in c)
    return (r&1)<<14|(g&1)<<13|(b&1)<<12|(r>>1)<<8|(g>>1)<<4|b>>1

def tile(px):
    """16×16 の色の番号を、ネオジオ CD のスプライトの形にする：右上・右下・左上・左下の 8×8 の順。
    1 行 4 バイトで、ビットの面は 1・0・3・2 の順。最下位のビットが左端。"""
    o=bytearray()
    for bx,by in((8,0),(8,8),(0,0),(0,8)):
        for y in range(8):
            row=px[by+y,bx:bx+8]
            o+=bytes(sum((int(row[i])>>p&1)<<i for i in range(8)) for p in PLANES)
    return bytes(o)
PLANES=(1,0,3,2)

def build():
    tiles={bytes(128):0};maps=[]
    for imgs in([disc(k) for k in range(SPIN)],[fire(k) for k in range(FIRE)],[star(0),star(1)]):
        m=[]
        for im in imgs:
            for tx in range(im.shape[1]//16):
                for ty in range(im.shape[0]//16): m.append(tiles.setdefault(tile(im[ty*16:ty*16+16,tx*16:tx*16+16]),len(tiles)))
        maps.append(m)
    return tiles,maps

if __name__=='__main__':
    tiles,maps=build()
    for k in range(FIRE):
        f=fire(k);n=int((f[2:4]>0).sum()+(f[-4:-2]>0).sum()+(f[:,2:4]>0).sum()+(f[:,-4:-2]>0).sum())
        if n: print('炎',k,'番が絵の端に届いている：',n,'ドット')
    print('タイル',len(tiles),'枚',len(tiles)*128//1024,'KB')
    c=lz.pack(b''.join(tiles));assert lz.unpack(c)==b''.join(tiles);(R/'splash_tiles.dat').write_bytes(c);print('圧縮して',len(c)//1024,'KB')
    words=lambda name,note,w,n:f'{name}:   /* {note} */\n'+''.join('    .word '+','.join(f'0x{i&0xffff:x}' for i in w[k:k+n])+'\n' for k in range(0,len(w),n))
    g=np.random.default_rng(7);st=[int(i) for _ in range(STARS) for i in (g.integers(-16,336)*16,g.integers(-16,224)*16)]
    s='/* tools/cd/make_splash.py が作るファイル。手で直さない。起動画面の表。タイルの絵は splash_tiles.dat。 */\n'
    for n,v in(('SP_BYTES',len(tiles)*128),('SP_LEN',LEN),('SP_STARS',STARS),('SP_DW',DW),('SP_DH',DH),('SP_FW',FW),('SP_FH',FH),('SP_FX',FX),('SP_FY',FY),('SP_DOT',maps[2][0]),('SP_STREAK',maps[2][1])): s+=f'    .equ {n},{v}\n'
    for n,note,p in(('sp_pal_disc','色の組：CD',DISC),('sp_pal_fire','色の組：炎',FLAME),('sp_pal_star','色の組：星',STAR)): s+=words(n,note,([0x8000]+[neo(c) for c in p]+[0]*15)[:16],8)
    s+=words('sp_disc',f'CD のタイルの番号。1 コマは縦 {DH} 枚 × {DW} 列、{SPIN} コマ',maps[0],DH)
    s+=words('sp_fire',f'炎のタイルの番号。1 コマは縦 {FH} 枚 × {FW} 列、{FIRE} コマ',maps[1],FH)
    s+=words('sp_star',"星の始めの位置（横・縦、16 分の 1 ドット）",st,8)
    s+=words('sp_path','1 フレームごとの {中心の横, 縦, 縮小率, 左右反転, 星の横の速さ, 縦の速さ}',[i for q in path() for i in q],12)
    (R/'splash_data.s').write_text(s,encoding='utf-8',newline='\n')
    if len(sys.argv)>1:
        from PIL import Image
        def rgb(im,pal,base=None):
            o=np.zeros(im.shape+(3,),np.uint8) if base is None else base
            for i,c in enumerate(pal,1): o[im==i]=c
            return o
        cells=[]
        for k in range(4):
            s=np.zeros((224,320,3),np.uint8);X,Y=140,132
            for im,pal,ox,oy in((fire(k*2),FLAME,FX,FY),(disc(k*4),DISC,DW*8,DH*8)):
                for yy in range(im.shape[0]):
                    for xx in range(im.shape[1]):
                        px,py=X-ox+xx,Y-oy+yy
                        if im[yy,xx] and 0<=px<320 and 0<=py<224: s[py,px]=pal[im[yy,xx]-1]
            cells.append(s)
        a=np.vstack([np.hstack(cells[:2]),np.hstack(cells[2:])]);Image.fromarray(a).resize((1280,896),0).save(sys.argv[1])
