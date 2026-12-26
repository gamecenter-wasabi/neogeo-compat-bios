"""ローディング画面の表示板（青い地に緑の縁取りと緑の文字）を描く。make_loading.py が読み込む。
色の取り合わせと大きさは本物の画面に寄せ、文字は下の LETTERS の線（自作）を太らせて描く。フォントも本物の絵も使わない。
単独で動かすと、確認用の絵を書き出す：python loading_board.py 出力先.png"""
import numpy as np
W,H=176,48                                      # 22×6 タイル。画面の横 72・縦 24 ドット目に置く（板は縦 30〜70 に見える）
X0,Y0,X1,Y1=1,6,174,46                          # 板の外側の線（ドット。174×41）
Z=8                                             # 縁をなめらかにするため、8 倍の細かさで描いてから縮める
GREEN,MID,DARK=(0,255,80),(0,170,64),(0,96,72)  # 文字と縁取り：明るい所、縁の中間、縁の暗い所
# 文字の形。横 0〜w・縦 0〜1 の線の一覧。('a',中心x,中心y,半径x,半径y,始めの角,終わりの角) は円弧（度。0＝右、90＝下）
LETTERS={
 'N':(.78,[[(0,1),(0,0),(.78,1),(.78,0)]]),
 'O':(.90,[('a',.45,.5,.45,.5,0,360)]),
 'W':(1.16,[[(0,0),(.27,1),(.58,.22),(.89,1),(1.16,0)]]),
 'L':(.60,[[(0,0),(0,1),(.60,1)]]),
 'A':(.88,[[(0,1),(.44,0),(.88,1)],[(.17,.66),(.71,.66)]]),
 'D':(.82,[[(.36,0),(0,0),(0,1),(.36,1)],('a',.36,.5,.46,.5,-90,90)]),
 'I':(.0,[[(0,0),(0,1)]]),
 'G':(.88,[('a',.45,.5,.45,.5,30,318),[(.52,.56),(.88,.56),(.88,.86)]]),
 'P':(.68,[[(0,1),(0,0),(.42,0)],('a',.42,.28,.26,.28,-90,90),[(.42,.56),(0,.56)]]),
 'E':(.62,[[(.62,0),(0,0),(0,1),(.62,1)],[(0,.5),(.52,.5)]]),
 'S':(.68,[('a',.34,.26,.32,.26,90,330),('a',.34,.76,.34,.24,-90,150)]),
 'T':(.76,[[(0,0),(.76,0)],[(.38,0),(.38,1)]]),
}
def strokes(ch):
    """1 文字の幅と、折れ線の一覧（円弧も細かい折れ線にする）を返す。"""
    w,l=LETTERS[ch];o=[]
    for s in l:
        if s[0]=='a':
            _,cx,cy,rx,ry,a,b=s;t=np.radians(np.linspace(a,b,40));s=list(zip(cx+rx*np.cos(t),cy+ry*np.sin(t)))
        o.append(np.array(s,float))
    return w,o
def text(s,cx,y,h,sx,gap,thick):
    """文字列の濃さ（0〜1）を W×H の配列で返す。cx＝中心、y＝上の端、h＝高さ、sx＝高さ 1 に対する横の倍率、gap＝字の間、thick＝線の太さ（ドット）。"""
    hh=h-thick;adv=[round(strokes(c)[0]*hh*sx+thick+gap) if c!=' ' else round(h*.45*sx) for c in s];x=round(cx-(sum(adv)-gap)/2)      # 縦の線がドットの境目にそろうよう、整数にする
    yy,xx=(np.mgrid[:H*Z,:W*Z]+.5)/Z;m=np.zeros((H*Z,W*Z),bool)
    for c,a in zip(s,adv):
        if c!=' ':
            for p in strokes(c)[1]:
                q=np.stack([x+thick/2+p[:,0]*hh*sx,y+thick/2+p[:,1]*hh],1)
                for (ax,ay),(bx,by) in zip(q[:-1],q[1:]):       # 線分からの距離が太さの半分以内なら塗る
                    dx,dy=bx-ax,by-ay;t=np.clip(((xx-ax)*dx+(yy-ay)*dy)/(dx*dx+dy*dy+1e-9),0,1)
                    m|=np.maximum(abs(xx-ax-t*dx),abs(yy-ay-t*dy))<thick/2 if dx==0 or dy==0 else np.hypot(xx-ax-t*dx,yy-ay-t*dy)<thick/2
        x+=a
    return m.reshape(H,Z,W,Z).mean((1,3))
def octagon(d):                                 # 角を落とした板の内側（外側の線から d ドット入った所）
    y,x=np.mgrid[:H,:W];c=5
    return (x>=X0+d)&(x<X1+1-d)&(y>=Y0+d)&(y<Y1+1-d)&(np.minimum(x-X0,X1-x)+np.minimum(y-Y0,Y1-y)>=c+d*1.4)
def draw():
    """表示板の絵（H×W×3）を返す。使う色は 12 色以内。"""
    a=np.zeros((H,W,3),int);k=(np.arange(H)-Y0-2)/(Y1-Y0-4);v=np.clip(1-abs(k-.47)*2,0,1)          # 地の青：中ほどが明るい
    lv=np.array([48,88,124,160,200,240])[np.clip((v**.6*6.4).astype(int),0,5)]
    a[...,2]=lv[:,None];a[~octagon(3)]=0;f=octagon(0)&~octagon(2);a[f]=GREEN
    t=np.maximum(text('NOW LOADING',W/2,12,16,.84,2,2),text('PLEASE WAIT',W/2,33,8,1.35,2,2))
    a[t>.12]=DARK;a[t>.34]=MID;a[t>.58]=GREEN
    return a.astype('u1')
if __name__=='__main__':
    import sys
    from PIL import Image
    b=draw();print(len(np.unique(b.reshape(-1,3),axis=0)),'色');Image.fromarray(b).resize((W*6,H*6),0).save(sys.argv[1])
