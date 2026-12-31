"""Meshes and rasteriser for the heart, see heart.py. Needs FORGE_HEART_MODEL: the folder model/ of the npm package @dagno/anatomy-model.
Data: BodyParts3D, (c) The Database Center for Life Science, CC BY 4.0, as prepared by Human Atlas and Dagno.
"""
import json,gzip,numpy as np,sys,time
from numba import njit,prange
from PIL import Image
from scipy.ndimage import gaussian_filter as G, minimum_filter
import os
M=os.environ['FORGE_HEART_MODEL'].rstrip('/')+'/'
d=json.load(open(M+'atlas.json'));bb={}
COR=('coronary','cardiac vein','interventricular branch','interventricular vein','marginal vein','conus artery','vein of left ventricle','ventricular branch','Coronary sinus')
BIG={'Pulmonary trunk','Arch of aorta','Ascending aorta','Superior vena cava','Inferior vena cava','Brachiocephalic artery','Left common carotid artery','Left subclavian artery','Left pulmonary artery','Right pulmonary artery','Left superior pulmonary vein','Left inferior pulmonary vein','Right superior pulmonary vein','Right inferior pulmonary vein'}
PSYS=[]
def parts():
    for p in d['parts']:
        n=p['name'];c=None
        if p['id']=='FJ2428':c=0
        elif p['id'] in('FJ2438','FJ2439'):c=1
        elif n in BIG:c=2
        elif p['system'] in('arterial','venous') and any(s in n for s in COR) and 'eptal' not in n:c=3 if p['system']=='arterial' else 4
        if c is None: continue
        k=p['chunk']
        if k not in bb: bb[k]=gzip.open(M+d['chunks'][k]['gzip']).read()
        B=bb[k];v=np.frombuffer(B,'<f4',p['vertexCount']*3,p['positions']).reshape(-1,3)
        nn=np.frombuffer(B,'<i2',p['vertexCount']*3,p['normals']).reshape(-1,3)/32767.
        q=p['indexCount']
        t=np.frombuffer(B,'<u4',q,p['indices']).reshape(-1,3)
        PSYS.extend([n,p['system']])
        yield c,v.astype('f8'),nn,t.astype('i8')
V=[];N=[];T=[];C=[];I=[];VB=[];o=0;i=1
for c,v,n,t in parts():
    V.append(v);VB.append(np.full(len(v),c!=2));N.append(n);T.append(t+o);C.append(np.full(len(t),c));I.append(np.full(len(t),(900 if PSYS[-1]=='arterial' or 'pulmonary' in PSYS[-2] else 901) if c==2 else i));o+=len(v);i+=1
V=np.concatenate(V);VB=np.concatenate(VB)[:,None];N=np.concatenate(N);T=np.concatenate(T);C=np.concatenate(C);I=np.concatenate(I)
@njit(cache=True)
def raster(P,Nn,O,T,C,I,W,H,ylo,yhi,xlo,xhi):
    Z=np.full((H,W),-1e9);nb=np.zeros((H,W,3));ob=np.zeros((H,W,3));cb=np.full((H,W),-1);ib=np.zeros((H,W),np.int64)
    for f in range(len(T)):
        a,b,c=T[f];x0,y0=P[a,0],P[a,1];x1,y1=P[b,0],P[b,1];x2,y2=P[c,0],P[c,1]
        D=(x1-x0)*(y2-y0)-(x2-x0)*(y1-y0)
        if abs(D)<1e-12: continue
        for y in range(max(0,int(min(y0,y1,y2))),min(H-1,int(max(y0,y1,y2))+1)+1):
            for x in range(max(0,int(min(x0,x1,x2))),min(W-1,int(max(x0,x1,x2))+1)+1):
                u=((x-x0)*(y2-y0)-(x2-x0)*(y-y0))/D;v=((x1-x0)*(y-y0)-(x-x0)*(y1-y0))/D
                if u<0 or v<0 or u+v>1: continue
                w=1-u-v;z=w*P[a,2]+u*P[b,2]+v*P[c,2]
                if z<=Z[y,x]: continue
                q=w*O[a]+u*O[b]+v*O[c]
                if C[f]==2 and (q[1]>yhi or q[1]<ylo or q[0]<xlo or q[0]>xhi): continue
                Z[y,x]=z;nb[y,x]=w*Nn[a]+u*Nn[b]+v*Nn[c];ob[y,x]=q;cb[y,x]=C[f];ib[y,x]=I[f]
    return Z,nb,ob,cb,ib
@njit(cache=True)
def h3(i,j,k):
    n=(i*374761393+j*668265263+k*1274126177)&0xffffffff
    n=((n^(n>>13))*1274126177)&0xffffffff
    return ((n^(n>>16))&0xffff)/65535.
@njit(cache=True)
def noise(p0,p1,p2):
    i=int(np.floor(p0));j=int(np.floor(p1));k=int(np.floor(p2));f=p0-i;g=p1-j;h=p2-k
    f=f*f*(3-2*f);g=g*g*(3-2*g);h=h*h*(3-2*h);r=0.
    for a in(0,1):
        for b in(0,1):
            for c in(0,1): r+=(f if a else 1-f)*(g if b else 1-g)*(h if c else 1-h)*h3(i+a,j+b,k+c)
    return r
@njit(parallel=True,cache=True)
def fibres(ob,on,cb,ax,F,L):
    H,W=cb.shape;R=np.zeros((H,W))
    for y in prange(H):
        for x in range(W):
            c=cb[y,x]
            if c<0 or c>2: continue
            p=ob[y,x].copy();n=on[y,x]
            # kierunek włókien: skośnie dookoła osi serca
            t=np.array([ax[1]*n[2]-ax[2]*n[1],ax[2]*n[0]-ax[0]*n[2],ax[0]*n[1]-ax[1]*n[0]])
            l=ax-(ax@n)*n
            if c==0: e=t*0.72+l*0.70
            elif c==1: e=t*0.95-l*0.3
            else: e=np.array([n[1],-n[0],0.15])
            e/=np.sqrt((e**2).sum())+1e-6
            s=0.;m=12
            for k in range(-m,m+1):
                q=(p+e*(L*k/m))
                s+=noise(q[0]*F,q[1]*F,q[2]*F)*.65+noise(q[0]*F*2.1,q[1]*F*2.1,q[2]*F*2.1)*.35
            R[y,x]=s/(2*m+1)-.5
    return R
def render(S=900,level=.71,yaw=-8,pitch=4,beat=0.,ss=2,lime=(198,241,53),pad=.055,mode='',yhi=1.402,ylo=1.2385,xhi=.070,cy=1.3215,span=.158):
    W=H=S*ss
    c0=np.array([.020,cy,.02]);O=V.copy()
    a=np.radians(yaw);b=np.radians(pitch)
    R=np.array([[1,0,0],[0,np.cos(b),-np.sin(b)],[0,np.sin(b),np.cos(b)]])@np.array([[np.cos(a),0,np.sin(a)],[0,1,0],[-np.sin(a),0,np.cos(a)]])
    X=V.copy()
    if beat:
        base=np.array([.005,1.345,.0]);r=X-base;w=np.clip((1.352-X[:,1])/.05,0,1)[:,None]*np.clip((X[:,:1]+.035)/.035,.1,1)*VB
        X=X+(-r*w*.075+np.array([0,.0,.004])*w)*beat
    P=(X-c0)@R.T;Nr=N@R.T
    sc=W*(1-2*pad)/span
    P=np.stack([W/2+P[:,0]*sc,H/2-P[:,1]*sc,P[:,2]*sc],1)
    Z,nb,ob,cb,ib=raster(P,Nr,O,T,C,I,W,H,ylo,yhi,-.0405,xhi)
    m=cb>=0
    nb/=np.linalg.norm(nb,axis=2,keepdims=True)+1e-9
    inner=nb[...,2]<-0.05; nb[inner]*=-1
    on=nb@R
    ax=np.array([.56,-.70,.44]);ax/=np.linalg.norm(ax)
    fb=fibres(ob,on,cb,ax,2300.,.0042)
    # nierówność powierzchni z włókien
    hgt=G(fb,.5*ss)*np.where(cb==2,2.,np.where(cb==1,8,11))*ss*1.6
    gy,gx=np.gradient(hgt);lim=1.2;gx=np.clip(gx,-lim,lim);gy=np.clip(gy,-lim,lim)
    n=nb.copy();n[...,0]-=gx*m;n[...,1]+=gy*m;n/=np.linalg.norm(n,axis=2,keepdims=True)+1e-9
    Zf=np.where(m,Z,Z[m].min()-60*ss)
    ao=np.zeros((H,W))
    for s,k in((3,.9),(9,.9),(26,.8)):
        s*=ss;q=(G(Zf,s)-Zf)/s; ao+=k*np.clip(q,0,1.4)
    ao=np.exp(-1.15*ao)
    def L(v,p=1):
        v=np.array(v,float);v/=np.linalg.norm(v);return np.clip(n@v,0,1)**p
    dif=.16+.62*L((-.35,.75,.75))+.30*L((.9,.25,.35))+.12*L((0,0,1))
    spec=.20*L((-.25,.55,.95),26)+.10*L((.75,.35,.7),18)
    rim=np.clip(1-np.abs(n[...,2]),0,1)**3*.20
    sh=(dif*(1+fb*2.6)+rim)*ao
    # kontury między częściami
    e=np.zeros((H,W),bool);r=ss
    for dy,dx in((0,r),(r,0)):
        q=(np.roll(ib,(dy,dx),(0,1))!=ib)&(np.abs(np.roll(Zf,(dy,dx),(0,1))-Zf)>1.0*ss)|(np.roll(cb,(dy,dx),(0,1))!=cb)&((cb<3)&(np.roll(cb,(dy,dx),(0,1))<3)); e|=q
    line=1-.75*np.clip(G(e.astype(float),.7*ss)*1.8,0,1)
    alb=np.select([cb==0,cb==1,cb==2,cb==3,cb==4],[.36,.31,.19,.52,.17],0.)
    base=alb[...,None]*np.array([1.,1.01,1.04])
    y0,y1=1.254,1.366
    wob=.0016*np.sin(ob[...,0]*170)+.0010*np.sin(ob[...,0]*390+1)+.012*(ob[...,2]-.03)
    yy=(ob[...,1]+wob-y0)/(y1-y0)
    f=np.clip((level-yy)/.012+.5,0,1)*(cb!=2) if level>0 else np.zeros((H,W))
    li=np.array(lime)/255.
    la=np.select([cb==0,cb==1,cb==3,cb==4],[.86,.74,1.2,.34],0.)
    base=base*(1-f[...,None])+la[...,None]*li**1.5*f[...,None]
    if mode=='naczynia':
        k=f*np.where(cb==3,1,.10);base=alb[...,None]*np.array([1.,1.01,1.04])*(1-k[...,None])+(np.where(cb==3,1.7,.75)*k)[...,None]*li**1.5
    if mode=='czerwien':
        rd=np.array([.50,.075,.055]);am=np.select([cb==0,cb==1,cb==2,cb==4],[1.,.85,.0,.35],0)[...,None]
        base=np.where((cb==2)[...,None],np.array([.30,.17,.15]),am*rd);base=np.where((cb==3)[...,None],np.array([.5,.12,.09])*(1-f[...,None])+1.7*f[...,None]*li**1.5,base)
    col=base*sh[...,None]*1.42+spec[...,None]*ao[...,None]*(.55+.45*(1-f[...,None]))*np.where(cb>=3,.6,1)[...,None]
    col=np.where(inner[...,None],col*.28,col)*line[...,None]
    if 0<level<1:
        g=np.exp(-((yy-level)/.007)**2)*(cb!=2)*m; g2=np.exp(-((yy-level)/.045)**2)*(cb!=2)*m
        col+=(g*.75+g2*.16)[...,None]*li*(.35+.65*ao)[...,None]
    col=np.where(m[...,None],np.clip(col,0,None),0)
    col=col/(1+.18*col); col=np.clip(col,0,1)**(1/1.45)
    al=m.astype(float)
    glow=G((f*m),16*ss)*(.33 if not mode else .12)*(1-m) if level>0 else np.zeros((H,W))
    A=al+glow*(1-al)
    rgb=(col*al[...,None]+li*glow[...,None])/np.maximum(A,1e-6)[...,None]
    pm=np.dstack([rgb*A[...,None],A]).reshape(S,ss,S,ss,4).mean((1,3))
    A=pm[...,3:];o=np.dstack([np.where(A>0,pm[...,:3]/np.maximum(A,1e-6),0),A])
    return Image.fromarray((np.clip(o,0,1)*255+.5).astype('u1'))
def on(im,bg=(23,25,28)):
    b=Image.new('RGBA',im.size,bg+(255,));b.alpha_composite(im);return b.convert('RGB')
