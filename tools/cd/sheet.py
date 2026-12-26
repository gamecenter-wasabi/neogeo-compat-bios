"""撮った画面を 1 枚に並べる。使い方：sheet.py 出力.png 列数 画像…"""
import sys
from PIL import Image
o,c=sys.argv[1],int(sys.argv[2]);L=sys.argv[3:]
I=[Image.open(p).convert('RGB').resize((200,140)) for p in L]
S=Image.new('RGB',(c*202,((len(I)+c-1)//c)*142))
for i,m in enumerate(I): S.paste(m,(i%c*202,i//c*142))
S.save(o)
