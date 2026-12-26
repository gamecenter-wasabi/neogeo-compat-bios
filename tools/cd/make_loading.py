"""CD 版のローディング画面の絵を作り、loading_tiles.dat と loading_data.s に書く。loading.s が読み込む。
使い方：python tools/cd/make_loading.py シート.png [確認用の絵の出力先.png]（numpy と Pillow が要る）
  シート.png は、画像生成 AI で描いた走るロボットの 4 ポーズ（2×2 マス）。動きは loading_robot.py、表示板は loading_board.py、ゲージはこのファイルの gauge が作る。
FIX のタイルは 8×8 ドット・32 バイト。1 枚に使える色は 15 色と透明。透明は使わず、黒も色として塗る（ゲームのスプライトが後ろに
残っている作品があり、透明だと見えてしまうため。本物の BIOS の画面も、余白を黒で塗っている）。
タイルの番号：0〜$FF＝表示板とゲージ（$20 と $FF は黒一色。fix_clear が画面を埋めるのに使う）、$100〜$2FF＝動く絵（ゲームの絵がある時は上書きされる）。"""
import sys,pathlib
import numpy as np
from PIL import Image
from loading_robot import run_frames
from loading_board import draw
R=pathlib.Path(__file__).resolve().parents[2]
BW,BH=22,6                                      # 表示板の大きさ（タイル）。画面の横 9〜30 番目、上から 5 行目（見える所の 24 ドット目。板の絵は 30 ドット目から）
BPOS=0x7000+9*32+5
GPOS=0x7000+11*32+13                            # ゲージの左の端。中は 16 タイル＝128 ドット
APOS,AW,AH=0x7000+16*32+17,8,8                  # 走るロボット：64×64 ドット。ここに書く位置は画面の中央で、実際の位置は loading.s の ld_run が決める
BLACK=15                                        # 黒の番号
PB,PG,PA=1,2,3                                  # 色の組：表示板、ゲージ、動く絵

def quant(frames,n=14):
    """絵の一覧を、共通の n 色（1〜14 番）と黒（15 番）にする。返す物：（番号の配列の一覧, 色の配列）"""
    a=np.stack([np.asarray(f) for f in frames]);k,h,w,_=a.shape;m=a.max(3)<30
    q=Image.fromarray(a.reshape(k*h,w,3)).quantize(n,Image.MEDIANCUT,kmeans=3,dither=Image.NONE)
    p=np.array(q.getpalette()[:3*n]).reshape(-1,3);i=np.asarray(q).reshape(k,h,w).astype(int)+1;i[m]=BLACK
    return list(i),np.vstack([p,[0,0,0]])
def color(c):                                   # 本体の色：赤・緑・青を 5 ビットずつ。最下位のビットは 12〜14 にある
    r,g,b=(min(31,round(int(v)*31/255)) for v in c)
    return (r&1)<<14|(g&1)<<13|(b&1)<<12|r>>1<<8|g>>1<<4|b>>1
def tile(px): return bytes(int(px[y][c])|int(px[y][c+1])<<4 for c in(4,6,0,2) for y in range(8))
class Bank:
    """タイルを番号の範囲へ詰める。同じ絵は 1 枚にまとめる。"""
    def __init__(s,a,b,keep=()): s.n=[i for i in range(a,b) if i not in keep];s.d={}
    def put(s,px):
        t=tile(px)
        if t not in s.d: s.d[t]=s.n.pop(0)
        return s.d[t]
    def many(s,px): return [s.put(px[y:y+8,x:x+8]) for y in range(0,px.shape[0],8) for x in range(0,px.shape[1],8)]
def gauge():
    """ゲージの絵。上下 2 段×（塗り 0〜8 ドット、左の端、右の端）。色：1＝塗り、2＝塗りの中央の明るい線、3〜5＝金具の明るい順、6＝溝の中央の線、7＝溝。
    縦 9 ドット（タイルの上から 3〜11 ドット目）、両端を入れて横 144 ドット。大きさと色の取り合わせは本物の画面に寄せた。"""
    H=[0,0,0,3,5,1,1,2,1,1,5,4,0,0,0,0];G=[0,0,0,3,5,7,7,6,7,7,5,4,0,0,0,0]     # 塗った所と、まだの所の 1 列
    t=[]
    for n in range(9): t.append(np.array([H]*n+[G]*(8-n)).T)
    c=np.zeros((16,8),int)                      # 左の端：角を丸めた金具
    for x in range(8):
        y0,y1=(6,8) if x==0 else (4,10) if x==1 else (3,11)
        for y in range(y0,y1+1): c[y,x]=3 if y<=y0+1 else 5 if y>=y1-1 else 4
    t+=[c,c[:,::-1]]
    p=[(0,132,255),(0,244,255),(226,230,244),(158,164,184),(84,92,112),(0,56,214),(0,0,104)]
    p+=[(0,0,0)]*(BLACK-len(p))
    return [np.where(x[r*8:r*8+8]==0,BLACK,x[r*8:r*8+8]) for r in(0,1) for x in t],p

def main():
    lo=Bank(1,0x100,(0x20,0xff));hi=Bank(0x100,0x300);blank=np.full((8,8),BLACK);lo.d[tile(blank)]=0xff;hi.d[tile(blank)]=0xff
    d=draw();bp,bi=np.unique(d.reshape(-1,3),axis=0,return_inverse=True);bi=bi.reshape(d.shape[:2])   # 先頭は黒（値がいちばん小さい）
    assert len(bp)<=15 and not bp[0].any();bi[bi==0]=BLACK;bp=np.vstack([bp[1:],np.zeros((BLACK-len(bp)+1,3),int)])
    gt,gp=gauge()
    ai,ap=quant(run_frames(Image.open(sys.argv[1]).convert('RGB')))
    first=lo.n[0];tiles={}
    for k,x in enumerate(gt): tiles[lo.n.pop(0)]=tile(x)           # ゲージは決まった順に並べる（同じ絵でもまとめない）
    assert all(first+k in tiles for k in range(22)),'ゲージのタイルが続きの番号になっていない'
    put=lambda v,p:v if v==0xff else v|p<<12    # 黒一色のタイルは、色の組 0 で使う
    board=[put(v,PB) for v in lo.many(bi)];hi.n+=lo.n   # ロボットは $100〜$2FF に入り切らないので、看板の側の余りも使う
    print('余っているタイル',len(hi.n));anim=[put(v,PA) for f in ai for v in hi.many(f)]
    for k in(lo,hi): tiles.update({n:t for t,n in k.d.items()})
    tiles[0x20]=tiles[0xff]=tile(np.ones((8,8),int))              # 色の組 0 の 1 番＝黒
    end=max(tiles)+1;(R/'loading_tiles.dat').write_bytes(b''.join(tiles.get(n,bytes(32)) for n in range(end)))
    pal=np.zeros((16,16),int)
    for n,p in((PB,bp),(PG,gp),(PA,ap)): pal[n,1:1+len(p)]=[color(c) for c in p]
    pal[:,0]=pal[0,1]=0x8000
    w=lambda v:''.join('    .word '+','.join('0x%04x'%x for x in v[i:i+16])+'\n' for i in range(0,len(v),16))
    s='/* tools/cd/make_loading.py が作るファイル。手で直さない。ローディング画面の表。タイルの絵は loading_tiles.dat。 */\n'
    s+=f'    .equ LD_BYTES,{end*32}\n    .equ LD_GPOS,0x{GPOS:04x}             /* ゲージの左の端の、VRAM の番地 */\n    .equ LD_GTILE,0x{first|PG<<12:04x}            /* ゲージのタイルの頭（色の組を含む） */\n'
    s+='ld_tiles:\n    .incbin "loading_tiles.dat"\n    .even\nld_pal:                             /* 色の組 0〜15 */\n'+w(list(pal.reshape(-1)))
    s+=f'ld_board:                           /* 表示板：VRAM の番地、横、縦、タイル */\n    .word 0x{BPOS:04x},{BW},{BH}\n'+w(board)
    s+=f'ld_anim:                            /* 走るロボット：VRAM の番地、横、縦、枚数、待ち時間、タイル。loading.s の ld_run は、番地と待ち時間を使わず自分で決める */\n    .word 0x{APOS:04x},{AW},{AH},{len(ai)},3\n'+w(anim)
    (R/'loading_data.s').write_text(s,encoding='utf-8',newline='\n')
    print('使わなかったタイル',len(hi.n));print('タイル',len(tiles),'枚。表示板',len(lo.d),'動く絵',len(hi.d)-1,'枚、',len(ai),'コマ')
    if len(sys.argv)>2:                          # 確認用：1 コマずつ、画面の形に並べる
        o=Image.new('RGB',(320*min(4,len(ai)),224*((len(ai)+3)//4)))
        rgb=lambda i,p:np.vstack([[0,0,0],p])[i].astype('u1')
        for k,f in enumerate(ai):
            s=Image.new('RGB',(320,224));s.paste(Image.fromarray(rgb(bi,bp)),(72,24));x=88
            for col in range(18):
                n=9 if col==0 else 10 if col==17 else max(0,min(8,8*(k+1)*2-(col-1)*8))
                s.paste(Image.fromarray(rgb(np.vstack([gt[n],gt[n+11]]),np.array(gp))),(x+col*8,88))
            s.paste(Image.fromarray(rgb(f,ap)),(128,120));o.paste(s,(k%4*320,k//4*224))
        o.resize((o.width*2,o.height*2),0).save(sys.argv[2])
if __name__=='__main__': main()
