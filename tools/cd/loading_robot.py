"""ローディング画面で走るロボットの絵を作る。make_loading.py が読み込む。
元の絵は 画像生成 AI で描いたシート（2×2 マス。CD を頭の上に持って右へ走る 4 つのポーズ）。8 コマで 4 つのポーズを 1 回りさせる（1 ポーズ 2 コマ）。
CD の模様は計算で描き直し、8 コマで半周させる（向かい合う所が同じ模様なので、つながって見える）。"""
import numpy as np
from PIL import Image
N=8
DISC=(315,170,190,61)                           # 1 マスの中の CD の楕円：中心 x・y、横と縦の半径（元の絵のドット。4 マスとも同じ）
HANDS=((180,250),(378,446))                     # CD の前にある手の横の範囲。CD の中心より 32 ドット以上下で、CD の模様を描かない所
UP=(10,0,10,0)                                  # ポーズごとに体を持ち上げる量（元の絵のドット）。足が地面から離れた時に弾ませる
LEGS=425-6                                      # ここから下が、ポーズごとに違う足（境目の線を除いた後のドット）
SHADE=[(246,246,255),(190,188,216),(140,140,172),(0,246,255),(112,214,240),(206,204,230),(150,150,184),(228,228,244)]     # CD の半周分の模様（22.5 度ずつ）

def frames(sheet):
    """右向きの 8 コマを、高さ 64 ドット・左詰めの絵の一覧で返す。幅は全部同じ。"""
    a=np.asarray(sheet);h=a.shape[0]//2;c=[a[r*h+6:r*h+h-6,x*h+6:x*h+h-6] for r in(0,1) for x in(0,1)]     # 境目の白い線を除く
    c=[np.vstack([c[0][:LEGS],k[LEGS:]]) for k in c]                # 足より上は 1 枚目に統一する。わずかな違いでタイルが増えるのを防ぐ
    y,x=np.mgrid[:c[0].shape[0],:c[0].shape[1]];cx,cy,ra,rb=DISC;cx-=6;cy-=6;u,v=(x-cx)/ra,(y-cy)/rb;r=np.hypot(u,v)
    face=(r>.34)&(r<.93)
    for x0,x1 in HANDS: face&=~((y>cy+32)&(x>x0-6)&(x<x1-6))
    ang=(np.arctan2(v,u)/np.pi)%1;o=[]
    for n in range(N):
        p=n*4//N;b=c[p].copy();s=b.astype(int)
        m=face&((s.min(2)>70)|((s[...,1]>170)&(s[...,0]<130)))          # 灰色・白・水色の所だけ（黒い線と軸は残す）
        b[m]=np.array(SHADE)[((ang[m]-n/N)%1*len(SHADE)).astype(int)]
        o.append(np.roll(b,-UP[p],0))
    m=np.max([f.max(2)>40 for f in o],0);ys,xs=np.where(m.any(1))[0],np.where(m.any(0))[0]
    k=64/(ys[-1]+1-ys[0]);size=(round((xs[-1]+1-xs[0])*k),64)           # 8 コマを同じ範囲・同じ倍率で縮める
    return [Image.fromarray(f[ys[0]:ys[-1]+1,xs[0]:xs[-1]+1]).resize(size,Image.BOX) for f in o]
def run_frames(sheet):
    """64×64 の 16 枚：0〜7＝右向き、8〜15＝左向き（反転）。1 コマに 4 ドット進むのを 8 ドット単位の配置で見せるため、
    右向きは奇数番、左向きは偶数番の絵を 4 ドット右へずらす（loading.s の ld_run と対になっている）。"""
    f=frames(sheet);o=[]
    for left in(0,1):
        for n,g in enumerate(f):
            i=Image.new('RGB',(64,64));i.paste(g.transpose(Image.FLIP_LEFT_RIGHT) if left else g,(4*((n+left)%2),0));o.append(i)
    assert f[0].width<=60,'絵の幅が 60 ドットを超えると、ずらした時に切れる'
    return o
