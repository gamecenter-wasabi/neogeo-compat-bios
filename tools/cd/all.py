"""手持ちの CD を、指定した BIOS と Lua の台本で順に起動する。画面は出さない（-video none）。
使い方：all.py BIOSの名前 出力名 台本 秒数 [番号…]
  環境変数 JOBS＝同時に動かす数（既定 6。ディスクの読み込みが追い付く数にする）、NVFROM＝保存データを引き継ぐ元の出力名
結果は trace/出力名/番号/ に入る。MAME が 0 以外で終わった物を最後に表示し、1 本でもあれば終了コード 1 で終わる。"""
import sys,os,subprocess,shutil,concurrent.futures as cf
from common import W,TRACE,MAME,DISCS,disc_numbers,folder_name
HERE=os.path.dirname(os.path.abspath(__file__)).replace('\\','/')
def run(i):
    p=TRACE/o/f'{i:02d}'
    if p.exists(): shutil.rmtree(p)          # 前の回の結果が混ざらないようにする
    p.mkdir(parents=True)
    if os.environ.get('NVFROM'):             # 前の回の内蔵バックアップ RAM を写し、続きから起動する
        q=TRACE/os.environ['NVFROM']/f'{i:02d}'/'nvram'
        shutil.copytree(q,p/'nvram')
    a=[MAME,'neocdz','-cdrm',DISCS[i-1],'-rompath',str(W/'bios'/b),'-noreadconfig','-nowriteconfig','-noplugins','-window','-video','none','-sound','none','-skip_gameinfo','-nothrottle','-seconds_to_run',t,'-autoboot_delay','0','-autoboot_script',f'{HERE}/{s}']
    for k in('cfg','nvram','state','snapshot','diff','input','comment'): a+=[f'-{k}_directory',k]
    with open(p/'out.txt','w') as f:
        try: return i,subprocess.run(a,cwd=p,stdout=f,stderr=f,timeout=300,env=dict(os.environ,NEOGEO_CD_TOOLS=HERE)).returncode
        except subprocess.TimeoutExpired: return i,'時間切れ'
if __name__=='__main__':
    b,o,s,t=sys.argv[1:5]; folder_name(o); ids=disc_numbers(sys.argv[5:]); q=os.environ.get('NVFROM')
    if q:                                    # 引き継ぐ元を消したり、元が無いまま動かしたりしないように、先に調べる
        if folder_name(q)==o: sys.exit('NVFROM と出力名が同じです。元の保存データが消えるので、別の名前にしてください')
        if x:=[i for i in ids if not (TRACE/q/f'{i:02d}'/'nvram').exists()]: sys.exit(f'{q} に保存データの無いディスクがあります：{x}')
    with cf.ThreadPoolExecutor(int(os.environ.get('JOBS','6'))) as e: r=list(e.map(run,ids))
    bad=[x for x in r if x[1]!=0]; print(o,len(r),'本。0 以外で終わった物：',bad); sys.exit(1 if bad else 0)
