"""Hold a clip's light steady: scale each frame so the middle of the sky keeps frame 0's brightness (per channel, smoothed)."""
import subprocess,sys,numpy as np
src,dst=sys.argv[1],sys.argv[2]
W,H=1920,1080
p=subprocess.Popen(['ffmpeg','-loglevel','error','-i',src,'-vf','scale=1920:1080','-f','rawvideo','-pix_fmt','rgb24','-'],stdout=subprocess.PIPE)
fr=[]
while True:
    b=p.stdout.read(W*H*3)
    if len(b)<W*H*3: break
    fr.append(np.frombuffer(b,np.uint8).reshape(H,W,3))
band=lambda f:f[:H//3,W*2//5:W*3//5].reshape(-1,3).astype(float).mean(0)
ref=band(fr[0]); g=np.array([ref/np.maximum(band(f),1) for f in fr])
k=np.ones(5)/5; g=np.stack([np.convolve(np.pad(g[:,c],2,mode='edge'),k,'valid') for c in range(3)],1)
enc=subprocess.Popen(['ffmpeg','-loglevel','error','-y','-f','rawvideo','-pix_fmt','rgb24','-s',f'{W}x{H}','-r','24','-i','-','-c:v','libx264','-crf','14','-pix_fmt','yuv420p',dst],stdin=subprocess.PIPE)
for f,gg in zip(fr,g): enc.stdin.write(np.clip(f*gg,0,255).astype(np.uint8).tobytes())
enc.stdin.close(); enc.wait()
print(src,'gain range',g.min().round(2),g.max().round(2))
