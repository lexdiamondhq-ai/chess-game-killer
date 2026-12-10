"""Hold a clip's camera still: warp every frame back onto frame 0 (similarity, ORB+RANSAC on background)."""
import cv2,sys,numpy as np
src,dst=sys.argv[1],sys.argv[2]
orb=cv2.ORB_create(4000)
cap=cv2.VideoCapture(src); fr=[]
while True:
    ok,f=cap.read()
    if not ok: break
    fr.append(f)
H,W=fr[0].shape[:2]
g0=cv2.cvtColor(fr[0],cv2.COLOR_BGR2GRAY); k0,d0=orb.detectAndCompute(g0,None)
bf=cv2.BFMatcher(cv2.NORM_HAMMING,crossCheck=True)
out=cv2.VideoWriter(dst+'.tmp.avi',cv2.VideoWriter_fourcc(*'FFV1'),24,(W,H))
for f in fr:
    g=cv2.cvtColor(f,cv2.COLOR_BGR2GRAY); k,d=orb.detectAndCompute(g,None)
    m=bf.match(d,d0)
    pa=np.float32([k[x.queryIdx].pt for x in m]); pb=np.float32([k0[x.trainIdx].pt for x in m])
    M,_=cv2.estimateAffinePartial2D(pa,pb,method=cv2.RANSAC,ransacReprojThreshold=1.5)
    w=cv2.warpAffine(f,M,(W,H),flags=cv2.INTER_LANCZOS4,borderMode=cv2.BORDER_CONSTANT,borderValue=(0,0,0))
    valid=cv2.warpAffine(np.full((H,W),255,np.uint8),M,(W,H))
    hole=valid<250
    w[hole]=fr[0][hole]
    out.write(w)
out.release()
import subprocess
subprocess.run(['ffmpeg','-loglevel','error','-y','-i',dst+'.tmp.avi','-c:v','libx264','-crf','14','-pix_fmt','yuv420p',dst],check=True)
import os; os.remove(dst+'.tmp.avi')
