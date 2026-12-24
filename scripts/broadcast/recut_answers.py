"""The films that answer a lost piece, cut to time (2026-12-24, after Alex saw the Berserker's bull glitch).
Run after encode_cub.py and encode_rivals.py: it writes over four of their films in
ChessGameKiller/Broadcast/Films. The masters are in the project's shared files (cub-hall/ and
rival-landscapes/). Needs ffmpeg with libx265, numpy and OpenCV.
Usage: python3 recut_answers.py OUT_DIR [bull cub apprentice lionheart]

The rival makes his own move once his answer is over (`BroadcastClip.settles`), so the film has to be over
soon, and good all the way through:
- bull: for half a second in the middle of the stamp another bull looked out of the picture, wide-eyed. The
  hoof now goes up, hangs a moment and comes down without those frames.
- cub: he sits still for the first half second, which is cut; and a stray finger stood up from his fist for two
  seconds, which is painted out.
- apprentice, lionheart: five seconds of slow anger, so the reply cut into it. The same moves, at a livelier pace.
Each film is as long as `BroadcastClip.frames` says. Frames are counted from 1."""
import os,subprocess,sys
import cv2,numpy as np
P='/mnt/project-files/'
W,H=1920,1080
X265=['-c:v','libx265','-preset','slow','-crf','27','-tag:v','hvc1','-pix_fmt','yuv420p','-color_primaries','bt709','-color_trc','bt709','-colorspace','bt709','-color_range','tv','-an','-movflags','+faststart','-x265-params','log-level=error:keyint=48']

# Exact rounding: without it the way through RGB comes back two levels darker, and the picture would dim for a moment.
EXACT='+accurate_rnd+full_chroma_int+full_chroma_inp'

def read(path):
    """Every frame of a master, at the size of the app's films."""
    raw=subprocess.run(['ffmpeg','-loglevel','error','-i',P+path,'-vf',f'scale=1920:1080:flags=lanczos{EXACT}:in_color_matrix=bt709:in_range=tv,fps=24','-f','rawvideo','-pix_fmt','rgb24','-'],stdout=subprocess.PIPE,check=True).stdout
    return np.frombuffer(raw,np.uint8).reshape(-1,H,W,3)

def write(frames,name,out):
    enc=subprocess.Popen(['ffmpeg','-loglevel','error','-y','-f','rawvideo','-pix_fmt','rgb24','-s',f'{W}x{H}','-r','24','-i','-','-vf',f'scale=out_color_matrix=bt709:out_range=tv:flags=bicubic{EXACT}']+X265+[f'{out}broadcast-{name}.mp4'],stdin=subprocess.PIPE)
    n=0
    for f in frames: enc.stdin.write(f.tobytes()); n+=1
    enc.stdin.close()
    if enc.wait(): sys.exit(f'{name} did not encode')
    print('done',name,n,'frames',flush=True)

flow=cv2.DISOpticalFlow_create(cv2.DISOPTICAL_FLOW_PRESET_MEDIUM)
def between(a,b,t):
    """The picture a part t of the way from a to b, by following how the paint moves."""
    ga,gb=(cv2.cvtColor(f,cv2.COLOR_RGB2GRAY) for f in (a,b))
    there,back=flow.calc(ga,gb,None),flow.calc(gb,ga,None)
    x,y=np.meshgrid(np.arange(W,dtype=np.float32),np.arange(H,dtype=np.float32))
    move=lambda f,m,s: cv2.remap(f,x-m[...,0]*s,y-m[...,1]*s,cv2.INTER_LINEAR,borderMode=cv2.BORDER_REPLICATE)
    return cv2.addWeighted(move(a,there,t),1-t,move(b,back,1-t),t,0)

def at(master,place):
    """The master at a frame, or between two."""
    a=int(place); t=float(place-a)
    if t<.06: return master[a-1]
    if t>.94: return master[a]
    return between(master[a-1],master[a],t)

def paced(master,marks):
    """The master played at the pace the marks give, (frame out, frame in), easing from one to the next."""
    n=marks[-1][0]
    places=np.interp(np.arange(-3,n+4),*zip(*marks))
    places=np.convolve(places,np.ones(7)/7,'valid')
    places[0],places[-1]=marks[0][1],marks[-1][1]
    return (at(master,p) for p in places)

def bull(out):
    m=read('rival-landscapes/berserker/animal-take1.mp4')
    top=[56,56.75,57.35,57.7,57.7,57.2,55.8]
    write((at(m,p) for p in [*range(14,56),*top,*range(73,121)]),'berserker-bull',out)

def cub(out):
    m=read('cub-hall/cub-upset-take1.mp4')
    # The finger's last trace is on 75, on his way back to his chin.
    write((no_finger(m[p-1]) if 24<p<75 else m[p-1] for p in [*range(13,75),*range(76,122)]),'cub-upset',out)

def no_finger(f):
    """His fist without the finger that stands up from it, the fog behind it painted back."""
    x0,x1,y0,y1=1218,1276,524,566
    dark=cv2.GaussianBlur(cv2.cvtColor(f[y0:y1,x0:x1],cv2.COLOR_RGB2GRAY),(3,3),0)<158
    top=np.where(dark.any(0),dark.argmax(0),99)
    # The finger: a narrow run of columns that turn dark well above the fist's own edge.
    runs,start=[],None
    for x,tall in enumerate([*(top<18),False]):
        if tall and start is None: start=x
        if not tall and start is not None:
            if 5<=x-start<=22 and start>3: runs.append((start-3,x+4))
            start=None
    if not runs: return f
    a,b=min(runs,key=lambda r: abs((r[0]+r[1])/2-26))
    beside=lambda xs: np.median([top[x] for x in xs if 0<=x<len(top) and 18<=top[x]<99])
    left,right=beside(range(a-5,a)),beside(range(b,b+5))
    # Each row of fog runs on from its own left and right.
    box=f[y0:y1,x0:x1].astype(np.float32); u=np.linspace(0,1,b-a,dtype=np.float32)[None,:,None]
    row=lambda c: cv2.GaussianBlur(c.mean(1,keepdims=True),(1,5),0).reshape(-1,1,3)
    fog=row(box[:,a-4:a])*(1-u)+row(box[:,b:b+3])*u
    tip=max(0,int(top[a+3:b-4].min())-4); keep=np.zeros((y1-y0,x1-x0),np.float32)
    for x in range(a,b):
        v=(x-a)/(b-a); keep[tip:max(tip,round(left+(right-left)*v-2.5*np.sin(np.pi*v))),x]=1
    keep=cv2.GaussianBlur(keep,(3,3),0)[:,a:b,None]
    box[:,a:b]=box[:,a:b]*(1-keep)+fog*keep
    f=f.copy(); f[y0:y1,x0:x1]=box.round().clip(0,255).astype(np.uint8)
    return f

def apprentice(out):
    # The quill dips, he looks up at you, his eyes catch the fire, and he bends to his book again.
    m=read('rival-landscapes/apprentice/app-upset-final.mp4')
    write(paced(m,[(0,1),(22,58.6),(48,106.6),(74,178.6),(83,192)]),'apprentice-upset',out)

def lionheart(out):
    # His fist comes out from under his chin, clenched, and goes back. He sits still for the first moment.
    m=read('rival-landscapes/stab/lionheart_r-upset-final.mp4')
    write(paced(m,[(0,19),(74,128),(91,154)]),'lionheart-upset',out)

JOBS={'bull':bull,'cub':cub,'apprentice':apprentice,'lionheart':lionheart}
if __name__=='__main__':
    OUT=sys.argv[1].rstrip('/')+'/'
    os.makedirs(OUT,exist_ok=True)
    for job in (sys.argv[2:] or JOBS): JOBS[job](OUT)
