"""CD プレーヤーの画面の絵を作り、player_tiles.dat と player_data.s に書く。player.s が読み込む。
使い方：python tools/cd/make_player.py [確認用の絵の出力先.png]（neogeo フォルダから。numpy と Pillow が要る）
ロボットは player_robot.png と player_robot.txt（robot_from_gif.py が動画から作る）を使う。仮名の字の形は kana_font.txt に書いてある。ほかの絵は、全部ここで描いている。
出来る物：
  player_tiles.dat … 16×16 ドットのスプライトのタイル（0 番は空白）を、lz.py で圧縮した物
  player_data.s … 色の組、画面・小窓・ロボット・CD・指のタイルの表、FIX の数字と印と仮名のタイル"""
import pathlib,sys
import numpy as np
from PIL import Image
import lz
from make_splash import neo,tile
from make_screen import m as font,tile as fixtile
R=pathlib.Path(__file__).resolve().parents[2]
W,H=320,224

# 色の組。番号は 1 から。タイルの表では、上位 4 ビットがこの順番（0＝壁）
WALL=[(120,66,60),(110,58,53),(100,51,47),(88,43,40),(74,35,33),(58,26,25)]
# 1〜4＝板の明るい面から影、5＝いちばん暗い縁、6＝黒の線、7＝見出しの黄、8＝壁の色（板の角）、9＝表示窓の赤い字、10＝表示窓の黒、11〜13＝ボタンの面・光・影、14＝ボタンの記号、15＝GAME の窓の中
PANEL=[(150,176,168),(176,200,192),(208,226,218),(112,138,132),(72,94,90),(8,8,8),(255,224,40),WALL[2],(232,24,16),(4,8,8),(168,190,184),(222,236,230),(120,144,140),(8,8,8),(4,6,20)]
RED=PANEL[:13]+[(248,24,16)]+PANEL[14:]         # 記号だけを赤にした組。鳴っている間・押している間に使う
HAND=[(8,8,8),(255,255,255),(200,204,216),(150,156,176)]

def wall():
    """石の壁。64 ドットごとに同じ模様をくり返して、タイルの枚数を抑える。色の差は小さくして、目立たせない。"""
    g=np.random.default_rng(11);n=np.zeros((64,64))
    for step,amp in((16,1.0),(8,.6),(4,.35)):   # 粗さの違う乱数をなめらかにつないで重ねる
        k=64//step;a=g.random((k,k));y,x=np.mgrid[0:64,0:64]/step;i,j=y.astype(int),x.astype(int);fy,fx=y-i,x-j
        fy,fx=fy*fy*(3-2*fy),fx*fx*(3-2*fx)
        n+=amp*((a[i%k,j%k]*(1-fx)+a[i%k,(j+1)%k]*fx)*(1-fy)+(a[(i+1)%k,j%k]*(1-fx)+a[(i+1)%k,(j+1)%k]*fx)*fy)
    e=np.roll(n,1,0)-np.roll(n,-1,0)            # 上から光が当たった時の明るさ
    v=np.clip(np.round(2.6-e*4),1,5).astype(int)
    return np.tile(v,(4,5))[:H,:W]

def rect(a,x,y,w,h,c): a[y:y+h,x:x+w]=c
def text(a,s,x,y,c,wide=1,tall=1,bold=1):
    """自作の 5×7 の字で書く。wide・tall は拡大の倍率、bold は右へ太らせるドット数。1 文字の幅は 5×wide＋bold＋1。"""
    for ch in s:
        for r,row in enumerate(font.G.get(ch,['     ']*7)):
            for i,p in enumerate(row):
                if p=='#': rect(a,x+i*wide,y+r*tall,wide+bold,tall,c)
        x+=5*wide+bold+1
def width(s,wide=1,bold=1): return len(s)*(5*wide+bold+1)-1
def title(a,s,x,w,y):
    """黄色い見出し。黒い縁を付けて、x から幅 w の中央に置く。"""
    x+=(w-width(s,2,0))//2
    for dx in(-1,0,1):
        for dy in(-1,0,1): text(a,s,x+dx,y+dy,6,2,1,0)
    text(a,s,x,y,7,2,1,0)
def plate(a,x,y,w,h):
    """金属の板。角の 2 ドットは壁の色、左上に光、右下に影。"""
    rect(a,x,y,w,h,6);rect(a,x+1,y+1,w-2,h-2,3);rect(a,x+3,y+3,w-4,h-4,5);rect(a,x+3,y+3,w-6,h-6,1)
    for i in range(y+4,y+h-4,2): a[i,x+4:x+w-4]=2 if i%8==4 else 1        # つや消しの板の、薄い横の筋
    for cx,cy in((x,y),(x+w-2,y),(x,y+h-2),(x+w-2,y+h-2)): rect(a,cx,cy,2,2,8)
def button(a,x,y,w,h,s=None):
    rect(a,x,y,w,h,6);rect(a,x+1,y+1,w-2,h-2,12);rect(a,x+2,y+2,w-3,h-3,13);rect(a,x+2,y+2,w-4,h-4,11)
    if s: text(a,s,x+(w-width(s))//2,y+(h-7)//2,14)
def tri(a,x,y,n,d):
    """横向きの三角（高さ 2n−1）。d＝1 なら右向き、−1 なら左向き。x・y は左上。"""
    for i in range(n):
        c=x+i if d>0 else x+n-1-i
        a[y+i:y+2*n-1-i,c]=14
def symbol(a,k,cx,cy):
    """ボタンの記号を、cx・cy を中心に描く。"""
    y=cy-4
    if k=='play': [tri(a,cx-5,y,5,1),rect(a,cx-6,y,2,9,14)]
    elif k=='stop': rect(a,cx-4,y,9,9,14)
    elif k=='pause': [rect(a,cx-4,y,3,9,14),rect(a,cx+2,y,3,9,14)]
    elif k in('ff','next'): [tri(a,cx-8,y,5,1),tri(a,cx-8+6,y,5,1)];k=='next' and rect(a,cx+5,y,2,9,14)
    elif k in('rew','prev'): [tri(a,cx+3,y,5,-1),tri(a,cx-3,y,5,-1)];k=='prev' and rect(a,cx-6,y,2,9,14)
    elif k=='rep': [rect(a,cx-4,y+1,8,2,14),rect(a,cx+4,y+2,2,5,14),rect(a,cx-2,y+6,7,2,14),tri(a,cx-6,y+4,4,-1)]

def screen(rep=0,close=0):
    """画面全体。rep＝繰り返しの印を付けた再生ボタン、close＝NUMBER KEY の字を CLOSE にした物。壁の所は 0 で返す。"""
    a=np.zeros((H,W),int)
    plate(a,16,16,160,192);title(a,'GAME',16,160,21)
    button(a,22,32,73,16,'MEMORY');button(a,97,32,73,16,'START')
    rect(a,22,52,148,150,5);rect(a,23,53,146,148,6);rect(a,24,54,144,146,15)
    plate(a,192,16,112,192);title(a,'CD PLAYER',192,112,21)
    button(a,197,32,102,16);symbol(a,'play',240 if rep else 248,40);rep and symbol(a,'rep',260,40)
    for i,(p,q) in enumerate((('stop','pause'),('prev','next'),('rew','ff'))):
        button(a,197,48+i*16,51,16);button(a,248,48+i*16,51,16);symbol(a,p,222,56+i*16);symbol(a,q,274,56+i*16)
    button(a,197,96,102,16,'CLOSE' if close else 'NUMBER KEY')
    rect(a,197,114,102,88,5);rect(a,198,115,100,86,10)
    text(a,'TRACK',202,118,9,1,1,0);text(a,'INDEX',256,118,9,1,1,0);text(a,'TIME',202,164,9,1,1,0)
    return a
def pad():
    """番号の小窓。96×112 ドット。1 段目が PROGRAM。"""
    a=np.zeros((112,96),int);plate(a,0,0,96,112);button(a,4,0,90,16,'PROGRAM')
    for i,s in enumerate('123456789'): button(a,4+i%3*30,16+i//3*16,30,16,s)
    button(a,4,64,30,16,'0');button(a,34,64,60,16,'+10');button(a,4,80,90,16,'CANCEL')
    return a

HAND_ART="""
.11.............
1221............
12221...........
.12221..........
..12221.........
...122211.......
....12222111....
..1112222222111.
.122122222222221
.122222222222221
..12222222222231
...1222222222231
....122222222331
.....1222222331.
......11333311..
........1111....
""".split()
def hand(): return np.array([[0 if c=='.' else int(c) for c in r] for r in HAND_ART])

WINX,WINY=24,54                                 # ロボットのいる窓の左上（画面のドット）。player_robot.png の 1 枚は、窓と同じ 144×146
SPIN=[(255,255,255),(255,150,214),(240,56,72),(255,120,24),(255,176,24),(255,228,72),(64,190,72),(32,184,164),(80,200,255),(56,112,240),(120,84,232),(208,88,232)]
DISC=SPIN+[(36,36,48),(226,232,240),(110,116,132)]          # 扇形の 12 色、縁、軸の明るい所と暗い所。扇形の色は、鳴っている間 player.s が順にずらして、回って見せる
def shots():
    """player_robot.txt の、1 枚ごとの CD の中心と傾き。1 行目の説明から半径も読む。"""
    L=pathlib.Path(__file__).with_name('player_robot.txt').read_text(encoding='utf-8').splitlines()
    return [float(v) for v in L[0].split('半径は ')[1].split('×')],[tuple(map(float,l.split())) for l in L[1:]]
TILT=4                                          # CD の傾きをそろえる刻み（度）。同じ傾きの絵を使い回して、タイルを減らす
def disc(e,r):
    """窓の大きさの絵の決まった場所（72,73）に、傾きが e、半径が r の CD を描く。色の番号 1〜12 が扇形。本当の位置は、置く時に足す。"""
    y,x=np.mgrid[0:146,0:144]+0.5;t=np.radians(round(e[2]/TILT)*TILT);x=x-72;y=y-73
    u,v=(x*np.cos(t)+y*np.sin(t))/r[0],(y*np.cos(t)-x*np.sin(t))/r[1];d=np.hypot(u,v)
    a=1+np.floor((np.arctan2(v,u)/(2*np.pi)+.5)*12).astype(int)%12
    a[d>.93]=13;a[d<.17]=14;a[d<.08]=15;a[d>1]=0
    return a
def robot():
    """player_robot.png の全部の絵を、同じ 15 色にする。[止まっている絵, その目を閉じた絵, 踊りの絵…], 色 を返す。"""
    p=np.array(Image.open(pathlib.Path(__file__).with_name('player_robot.png')).convert('RGBA'));on=p[...,3]>127
    c=p[...,:3].astype(int);pink=on&(c[...,0]>195)&(c[...,0]-c[...,1]>62)&(c[...,2]>95)      # 頬のピンク。面積が小さく、まとめて減らすと消えるので、別に 1 色を取る
    rest=on&~pink;q=Image.fromarray(p[...,:3][rest].reshape(1,-1,3)).quantize(14,Image.Quantize.MEDIANCUT,kmeans=3)
    pal=[tuple(int(v) for v in c) for c in np.array(q.getpalette()[:42]).reshape(-1,3)]+[(236,140,136)]
    o=sorted(range(15),key=lambda i:pal[i][0]*3+pal[i][1]*6+pal[i][2]);new=np.zeros(16,int);new[1+np.array(o)]=range(1,16)    # 色の番号を暗い順に付け直す。似た色の番号が近くなり、圧縮した時に小さくなる
    a=np.zeros(on.shape,int);a[rest]=np.array(q).ravel()+1;a[pink]=15;a=new[a];pal=[pal[i] for i in o];a=[a[:,i:i+144] for i in range(0,a.shape[1],144)]
    c=np.array([(0,0,0)]+pal);blue=(c[a[0]][...,2]>c[a[0]][...,0]+50)&(a[0]>0)       # 目と口＝水色のドット
    dark=1+int(np.argmin([sum(i) for i in pal]));line=np.bincount(a[0][blue]).argmax();b=a[0].copy();left=blue.copy()
    while left.any():                           # つながった水色のまとまりを 1 つずつ取り出す
        g=np.zeros(blue.shape,bool);y,x=np.nonzero(left);g[y[0],x[0]]=1
        while 1:
            n=g.copy();n[1:]|=g[:-1];n[:-1]|=g[1:];n[:,1:]|=n[:,:-1].copy();n[:,:-1]|=n[:,1:].copy();n&=left
            if (n==g).all(): break
            g=n
        left&=~g;y,x=np.nonzero(g)
        if y.max()-y.min()<12: continue         # 背の低い物は口なので残す
        w=g.copy()                              # 目のまわり 2 ドットの、薄い縁と光の点も黒くする。口は残す
        for _ in range(2): n=w.copy();n[1:]|=w[:-1];n[:-1]|=w[1:];n[:,1:]|=w[:,:-1];n[:,:-1]|=w[:,1:];w=n
        b[w&(~blue|g)]=dark
        x0,x1,m=x.min(),x.max(),(y.min()+y.max())//2+2
        for i in range(x0,x1+1):                # 目：上から下まで（中の白い光も）黒くして、下へふくらむ 2 ドットの線を引く
            k=y[x==i];b[k.min():k.max()+1,i]=dark;k=m+(i-x0>1)+(i-x0>3)-(x1-i<2)-(x1-i<4);b[k:k+2,i]=line
    return [a[0],b]+a[1:],pal
def frame(a,w,h):
    """窓の絵 a の、絵のある所を w×h 枚のタイルに入れる。(画面での左上の横, 縦, 切り出した絵) を返す。"""
    y,x=np.nonzero(a);x0,y0=x.min(),y.min();o=np.zeros((h*16,w*16),int);t=a[y0:y0+h*16,x0:x0+w*16];o[:t.shape[0],:t.shape[1]]=t
    return int(WINX+x0),int(WINY+y0),o
def tall(L):
    """絵の一覧がどれも入るタイルの枚数（横, 縦）。"""
    b=[np.nonzero(a) for a in L];return tuple(max(int(np.ptp(p[k]))//16+1 for p in b) for k in(1,0))

def seg(ch):
    """7 本の棒で書く数字。16×16。右へ少し傾ける。"""
    on={'0':'abcdef','1':'bc','2':'abdeg','3':'abcdg','4':'bcfg','5':'acdfg','6':'acdefg','7':'abcf','8':'abcdefg','9':'abcdfg','-':'g'}.get(ch,'')
    a=np.zeros((16,16),int);box=dict(a=(3,1,7,2),b=(10,2,2,6),c=(10,8,2,6),d=(3,13,7,2),e=(1,8,2,6),f=(1,2,2,6),g=(3,7,7,2))
    for k in on: x,y,w,h=box[k];rect(a,x,y,w,h,1)
    return np.array([np.roll(r,2-i*3//16) for i,r in enumerate(a)])
def icon(s): return np.array([[int(c=='#') for c in r] for r in s.split('/')])
ICON=[icon('......../#......./###...../#####.../#######./#####.../###...../#.......'),
      icon('......../..#####./..#####./......##/......##/......##/......##/......##'),icon('....#.../..###.../#######./..###.../....#.../......../......../........'),
      icon('##..##../##..##../##..##../##..##../##..##../##..##../##..##../##..##..'),icon('......../...##.../...##.../......../......../...##.../...##.../........')]
# 繰り返しの印は 16×8 ドットの矢印を、2 枚に分ける
REP=icon('........#####.../..........  ##../....#.......##../..###.......##../##############../..###.........../....#.........../................'.replace(' ','.'))

# 仮名の並び。番号 $80〜 と $C0〜 は、本物の BIOS が題名に使う番号と同じ順（この順でないと、ゲームの付けた題名が読めない）
KANA='あいうえおかきくけこさしすせそたちつてとなにぬねのはひふへほまみむめもやゆよらりるれろわをんぁぃぅぇぉゃゅょっ゛゜ー「」'.ljust(64)+'アイウエオカキクケコサシスセソタチツテトナニヌネノハヒフヘホマミムメモヤユヨラリルレロワヲンァィゥェォャュョッ゛゜ー、。'.ljust(64)
def kana():
    """kana_font.txt の字（1 行に、字と、7×7 ドットの絵を / でつないだ物）を、KANA の順に 8×8 の絵にして返す。"""
    g={l[0]:l[2:].split('/') for l in pathlib.Path(__file__).with_name('kana_font.txt').read_text(encoding='utf-8').splitlines() if l and l[1:2]==' ' and '/' in l}
    if x:=[c for c in KANA if c!=' ' and c not in g]: sys.exit('kana_font.txt に無い字：'+''.join(x))
    if x:=[c for c,r in g.items() if len(r)!=7 or any(len(q)!=7 or set(q)-set('.#') for q in r)]: sys.exit('kana_font.txt の形が 7×7 でない字：'+''.join(x))
    o=[]
    for c in KANA:
        a=np.zeros((8,8),int)
        if c!=' ': a[1:8,0:7]=[[int(q=='#') for q in r] for r in g[c]]         # 上の 1 行と右の 1 列は空ける
        o.append(a)
    return o

if __name__=='__main__':
    tiles={bytes(128):0};word=lambda t:'    .word '+','.join(f'0x{i&0xffff:x}' for i in t)+'\n'
    def cut(a,cols=None,rows=None):
        """絵をタイルに切り、左の列から、上から下の順に番号を返す。"""
        return [tiles.setdefault(tile(a[y*16:y*16+16,x*16:x*16+16]),len(tiles)) for x in(cols or range(a.shape[1]//16)) for y in(rows or range(a.shape[0]//16))]
    s='/* tools/cd/make_player.py が作るファイル。手で直さない。CD プレーヤーの画面の表。スプライトのタイルは player_tiles.dat。 */\n'
    w=wall();base=screen()
    # 板の影を壁に付ける。壁と板は、どのタイルでも混ざらない（板の角は、板の側の色の組に壁の色を入れてある）
    for x,y,ww,hh in((16,16,160,192),(192,16,112,192)): w[y+6:min(H,y+hh+7),x+ww:x+ww+8]=6;w[y+hh:y+hh+7,x+8:x+ww+8]=6
    full=[]
    for x in range(20):
        for y in range(14):
            t=base[y*16:y*16+16,x*16:x*16+16]
            full.append(tiles.setdefault(tile(t),len(tiles))|0x1000 if t.any() else tiles.setdefault(tile(w[y*16:y*16+16,x*16:x*16+16]),len(tiles)))
    s+='pl_screen:   /* 画面全体。縦 14 枚 × 20 列。上位 4 ビット：0＝壁の色の組、1＝板の色の組 */\n'+''.join(word(full[i:i+14]) for i in range(0,280,14))
    cols=range(12,19)
    for n,note,a,r in(('pl_row_play','再生ボタンの段（7 枚）',base,2),('pl_row_rep','同じ段の、繰り返しの印がある物',screen(rep=1),2),('pl_row_num','NUMBER KEY の段',base,6),('pl_row_close','同じ段の CLOSE',screen(close=1),6)): s+=f'{n}:   /* {note} */\n'+word(cut(a,cols,[r]))
    s+='pl_pad:   /* 番号の小窓。縦 7 枚 × 6 列 */\n'+word(cut(pad()))
    s+='pl_hand:   /* 指のカーソル */\n'+word(cut(hand()))
    rb,rp=robot();rad,pos=shots();pos=[pos[0]]+pos;ds=[disc(e,rad) for e in pos]          # 目を閉じた絵の CD は、止まっている絵と同じ
    (RW,RH),(DW,DH)=tall(rb),tall(ds)
    s+=f'pl_robot:   /* ロボットの絵 {len(rb)} 枚。0＝止まっている、1＝目を閉じた、2〜＝踊り。1 枚は {{ロボットの横・縦, CD の横・縦（画面のドット）, ロボットのタイル 縦 {RH} × {RW} 列, CD のタイル 縦 {DH} × {DW} 列}} */\n'
    for a,d,e in zip(rb,ds,pos): (x,y,a),(u,v,d)=frame(a,RW,RH),frame(d,DW,DH);s+=word([x,y,u+round(e[0]-72),v+round(e[1]-73)])+word(cut(a))+word(cut(d))
    data=b''.join(tiles);n=len(data)
    s+=''.join(f'    .equ {k},{v}\n' for k,v in(('PL_BYTES',n),('PL_DW',DW),('PL_DH',DH),('PL_DANCE',len(rb)-2),('PL_RW',RW),('PL_RH',RH)))
    for k,note,p in(('pl_pal','色の組：壁・板・記号が赤い板・指・CD・ロボットの順',WALL),('','',PANEL),('','',RED),('','',HAND),('','',DISC),('','',rp)):
        s+=(f'{k}:   /* {note} */\n' if k else '')+word(([0x8000]+[neo(c) for c in p]+[0]*15)[:16])
    s+='pl_spin:   /* CD の扇形の 12 色を 2 回くり返した物。読み始める所をずらして、回って見せる */\n'+word([neo(c) for c in SPIN]*2)
    fix=[]
    for ch in '0123456789- ':                   # 16×16 の数字は、左上・左下・右上・右下の順
        a=seg(ch);fix+=[a[y:y+8,x:x+8] for x in(0,8) for y in(0,8)]
    fix+=[ICON[0],REP[:,:8],REP[:,8:],ICON[3],ICON[4]]
    s+=f'    .equ PL_FIXN,{len(fix)}\npl_fix:   /* FIX のタイル：数字 0〜9・横線・空白（4 枚ずつ）、三角、繰り返しの矢印（2 枚）、一時停止、点 */\n'
    fx=lambda l:''.join('    .byte '+','.join(f'0x{b:02x}' for b in fixtile([[int(v) for v in r] for r in a]))+'\n' for a in l)
    s+=fx(fix)+'kana_tiles:   /* FIX のタイル：仮名 128 枚。文字の番号 $80〜$FF の順 */\n'+fx(kana())
    c=lz.pack_small(data,2);assert lz.unpack(c,2)==data;(R/'player_tiles.dat').write_bytes(c)
    (R/'player_data.s').write_text(s,encoding='utf-8',newline='\n')
    print('タイル',len(tiles),'枚',n//1024,'KB、圧縮して',len(c),'バイト')
    if len(sys.argv)>1:
        rgb=lambda a,p:np.array([(255,0,255)]+list(p),np.uint8)[a]
        def view(b,pd):
            o=rgb(w,WALL);o[b>0]=rgb(b,PANEL)[b>0]
            def put(a,p,x,y): y,x=int(y),int(x);t=o[y:y+a.shape[0],x:x+a.shape[1]];a=a[:t.shape[0],:t.shape[1]];t[a>0]=rgb(a,p)[a>0]
            n=5*pd;put(rb[n],rp,WINX,WINY);put(ds[n],DISC,WINX+round(pos[n][0]-72),WINY+round(pos[n][1]-73))
            if pd: put(pad(),PANEL,96,96)
            for ch,x,y in(('0',200,128),('5',216,128),('-',256,128),('-',272,128),('0',208,176),('1',224,176),('0',248,176),('4',264,176)): put(seg(ch),[(40,248,96)],x,y)
            put(ICON[4],[(40,248,96)],240,180);put(ICON[0],[(248,24,16)],200,152);put(REP,[(248,24,16)],216,152);put(ICON[3],[(248,24,16)],264,152)
            put(hand(),HAND,250,42);return o
        Image.fromarray(np.hstack([view(base,0),view(screen(1,1),1)])).resize((1280*1,448),0).save(sys.argv[1])
