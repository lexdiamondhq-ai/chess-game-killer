"""Phone-size copies of the four newer rivals' scenes for the app bundle (ChessGameKiller/Broadcast/Films):
the Apprentice's castle basement, the Hunter's snowy camp, the Berserker's battlefield and the Lionheart's
ruined hall (Alex, 2026-12-10). The masters (fal.ai, Kling v3 pro) are not in git: they are in the project's
shared files under rival-landscapes/. Needs ffmpeg with libx265, numpy and Pillow.
Usage: python3 encode_rivals.py OUT_DIR [hall ...]

Each scene is one painted picture with both players in it, the Wolf Knight on the left and the rival on the
right, made the same way as the Cub's forest (encode_cub.py): the rival's films are the whole picture, the
knight's are laid over them, cut to the left of SPLIT (feathered) and black outside it.

Every film plays as five seconds (120 frames), but for the ten-second "think" (the whole scene breathing).
Small moves were filmed open-ended and played forward then back (ping-pong), so some masters run 4 to 8
seconds: they are sped up or slowed to five. A few masters under stab/ were held still first (the camera drifted
in the open-ended take; OpenCV similarity warp back onto frame 0), so the two halves meet cleanly.

Then run recut_answers.py: it cuts the Berserker's bull and the Apprentice's and the Lionheart's upset to time."""
import sys,subprocess,os,numpy as np
from PIL import Image
P='/mnt/project-files/rival-landscapes/'
W,H=1920,1080
FEATHER=24
X265=['-c:v','libx265','-preset','slow','-crf','27','-tag:v','hvc1','-pix_fmt','yuv420p','-color_primaries','bt709','-color_trc','bt709','-colorspace','bt709','-color_range','tv','-an','-movflags','+faststart','-x265-params','log-level=error:keyint=48']

# Per scene: the masters' folder, where the knight's half ends (his hand never comes right of it, the rival's
# never left of it, measured on every film), the rival's films and the knight's. A name maps to its master.
HALLS={
 'apprentice':{'dir':'apprentice/','split':890,
  'rival':{'think':'bg-take1','lean':'app-lean-final','nod':'app-nod-final','near':'app-near-final',
           'far':'app-far-take1','strike':'app-strike-final','pleased':'app-pleased-take1',
           'upset':'app-upset-final','win':'app-win-take1','lose':'app-lose-final'},
  'knight':{'think':'bg-take1','nod':'wk-nod-take1','lean':'wk-lean-take2','near':'wk-near-take1',
            'far':'wk-far-take1','strike':'wk-far-take1','pleased':'wk-pleased-take1','wince':'wk-wince-take1'}},
 'hunter':{'dir':'hunter2/','split':930,
  'rival':{'think':'bg-take1','lean':'r-lean-final','nod':'r-nod-final','near':'r-near-take1',
           'far':'r-far-take1','strike':'r-strike-take1','pleased':'r-pleased-final',
           'upset':'../stab/hunter2_r-upset-final','win':'r-win-take1','lose':'r-lose-take1',
           # The horse when the Hunter loses a piece: a toss of the head, one hoof, both hooves.
           'horse-shake':'horse-shake-take1','horse-stamp':'horse-stamp1-take1','horse-stomp':'horse-stamp2-take1'},
  'knight':{'think':'bg-take1','nod':'../stab/hunter2_wk-nod-final','lean':'wk-lean-final','near':'wk-near-take1',
            'far':'wk-far-take1','strike':'wk-far-take1','pleased':'wk-pleased-final','wince':'wk-wince-final'}},
 'berserker':{'dir':'berserker/','split':935,
  # His open-ended nod changed the storm's light over the whole sky, which would show as a line down the
  # middle: his first, quieter nod stands in for it, and for his satisfaction (Alex disliked his pleased look).
  'rival':{'think':'bg-take1','lean':'../stab/berserker_r-lean-steady','nod':'r-nod-take1','near':'r-near-take1',
           'far':'r-far-take1','strike':'r-strike-take1','pleased':'r-nod-take1',
           'upset':'r-upset-take1','win':'r-win-take1','lose':'r-lose-take1',
           # The bull stamps when the Berserker loses a piece.
           'bull':'animal-take1'},
  'knight':{'think':'bg-take1','nod':'wk-nod-take1','lean':'wk-lean-take1','near':'wk-near-take1',
            'far':'wk-far-take1','strike':'wk-strike-take1','pleased':'wk-pleased-take1','wince':'wk-wince-take1'}},
 'lionheart':{'dir':'lionheart/','split':930,
  'rival':{'think':'bg-take1','lean':'r-lean-final','nod':'r-nod-final','near':'r-near-take1',
           'far':'r-far-take1','strike':'r-strike-take1','pleased':'r-pleased-final',
           'upset':'../stab/lionheart_r-upset-final','win':'r-win-final','lose':'r-lose-take1',
           # Now and then when he loses a piece: lightning through the hole in the roof, or the torches flare.
           'lightning':'ev-lightning-take3','flames':'ev-flames-glow'},
  'knight':{'think':'bg-take1','nod':'wk-nod-take1','lean':'wk-lean-take1','near':'wk-near-take1',
            'far':'wk-far-take1','strike':'wk-far-take1','pleased':'wk-pleased-final','wince':'wk-wince-take1',
            # The lightning lights his side too: his half of the same film plays with it.
            'lightning':'ev-lightning-take3'}},
}

def frames_of(name):
    return 240 if name=='think' else 120

def duration(path):
    return float(subprocess.run(['ffprobe','-v','error','-show_entries','format=duration','-of','csv=p=0',path],capture_output=True,text=True,check=True).stdout)

def vf(path,n):
    """Scale to 1920x1080 at 24 a second, and stretch a master that isn't n frames long to n frames."""
    d=duration(path); want=n/24
    stretch='' if abs(d-want)<0.1 else f'setpts=PTS*{want/d:.5f},'
    return f'{stretch}scale=1920:1080:flags=lanczos,fps=24,setsar=1'

def rival(hall,name,src,out):
    path=P+HALLS[hall]['dir']+src+'.mp4'; n=frames_of(name)
    subprocess.run(['ffmpeg','-loglevel','error','-y','-i',path,'-vf',vf(path,n),'-frames:v',str(n)]+X265+[out+f'broadcast-{hall}-{name}.mp4'],check=True)

def ramp(split):
    x=np.arange(W,dtype=np.float32)
    return np.clip((split+FEATHER-x)/(2*FEATHER),0,1)

def mask(hall,out):
    a=(np.tile(ramp(HALLS[hall]['split']),(H,1))*255).astype(np.uint8)
    img=Image.new('RGBA',(W,H),(255,255,255,0)); img.putalpha(Image.fromarray(a))
    img.resize((W//2,H//2),Image.BICUBIC).save(out+f'broadcast-{hall}-knight-mask.png',optimize=True)

def knight(hall,name,src,out):
    path=P+HALLS[hall]['dir']+src+'.mp4'; n=frames_of(name)
    keep=np.zeros(W,bool); keep[:HALLS[hall]['split']+FEATHER+32]=True; keep=keep[None,:,None]
    dec=subprocess.Popen(['ffmpeg','-loglevel','error','-i',path,'-vf',vf(path,n)+',scale=in_color_matrix=bt709:in_range=tv','-frames:v',str(n),'-f','rawvideo','-pix_fmt','rgb24','-'],stdout=subprocess.PIPE)
    enc=subprocess.Popen(['ffmpeg','-loglevel','error','-y','-f','rawvideo','-pix_fmt','rgb24','-s',f'{W}x{H}','-r','24','-i','-','-vf','scale=out_color_matrix=bt709:out_range=tv']+X265+[out+f'broadcast-{hall}-knight-{name}.mp4'],stdin=subprocess.PIPE)
    while True:
        b=dec.stdout.read(W*H*3)
        if len(b)<W*H*3: break
        enc.stdin.write((np.frombuffer(b,np.uint8).reshape(H,W,3)*keep).tobytes())
    enc.stdin.close(); enc.wait(); dec.wait()

def plate(hall,out):
    # The still is the films' own first frame, so nothing shifts when the first film fades in over it.
    path=P+HALLS[hall]['dir']+'bg-take1.mp4'
    subprocess.run(['ffmpeg','-loglevel','error','-y','-i',path,'-vf','scale=1920:1080:flags=lanczos','-frames:v','1','-q:v','3',out+f'broadcast-{hall}-plate.jpg'],check=True)

def encode(hall,out):
    plate(hall,out); mask(hall,out)
    for name,src in HALLS[hall]['rival'].items():
        rival(hall,name,src,out); print('done',hall,name,flush=True)
    for name,src in HALLS[hall]['knight'].items():
        knight(hall,name,src,out); print('done',hall,'knight',name,flush=True)

if __name__=='__main__':
    OUT=sys.argv[1].rstrip('/')+'/'
    os.makedirs(OUT,exist_ok=True)
    for h in (sys.argv[2:] or HALLS):
        encode(h,OUT)
