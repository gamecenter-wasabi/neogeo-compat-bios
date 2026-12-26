"""CD 版の BIOS が画面に出す文字の絵を作り、screen_data.s に書く。cd.s が .include で読み込む。
使い方：python tools/cd/make_screen.py（neogeo フォルダから）。字の形は、メガ CD 版の BIOS のために描いた 8×8 の自作の字（mega_cd/tools/gen_font.py の G）。
FIX のタイルは 8×8 ドット・32 バイト。1 バイトが横 2 ドット（下位 4 ビットが左）で、横の 4・5、6・7、0・1、2・3 番目の列の順に、上から 8 行ずつ並ぶ。"""
import pathlib,importlib.util
R=pathlib.Path(__file__).resolve().parents[2]
s=importlib.util.spec_from_file_location('gen_font',R.parent/'mega_cd/tools/gen_font.py');m=importlib.util.module_from_spec(s);s.loader.exec_module(m)
def tile(px):                                   # px[行][列]＝色の番号
    return [px[y][c]|px[y][c+1]<<4 for c in(4,6,0,2) for y in range(8)]
def glyph(code):                                # 上の 1 行と、左の 1 列・右の 2 列は空ける
    g=m.G.get(chr(code),['     ']*7)
    return tile([[0]*8]+[[0]+[int(c=='#') for c in row]+[0,0] for row in g])
def out(name,note,tiles):
    return f'{name}:                         /* {note} */\n'+''.join('    .byte '+','.join(f'0x{b:02x}' for b in t)+'\n' for t in tiles)
t='/* tools/cd/make_screen.py が作るファイル。手で直さない。FIX のタイル（1 枚 32 バイト）。 */\n'
t+=out('font_tiles','ASCII $20〜$7F の 96 字',[glyph(c) for c in range(0x20,0x80)])
(R/'screen_data.s').write_text(t,encoding='utf-8',newline='\n')
