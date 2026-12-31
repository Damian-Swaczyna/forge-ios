"""Renders the heart of the cardio card: a grey and a lime picture for each step of a beat.

Usage: FORGE_HEART_MODEL=... python3 heart.py <out_dir>   (needs numpy, numba, scipy, pillow)
Data:  BodyParts3D, (c) The Database Center for Life Science, CC BY 4.0. Changed: selected parts, cut vessels, new surface and light.
"""
import sys,os
import numpy as np
from heart_mesh import *
from numba import njit,prange
from scipy.ndimage import gaussian_filter as G, grey_closing, map_coordinates
from PIL import Image
@njit(parallel=True,cache=True)
def fbm(ob,m,F,oct,seed):
    H,W=m.shape;R=np.zeros((H,W))
    for y in prange(H):
        for x in range(W):
            if not m[y,x]: continue
            s=0.;a=.5;f=F
            for o in range(oct):
                s+=a*(noise(ob[y,x,0]*f+seed,ob[y,x,1]*f+31.7*o,ob[y,x,2]*f+7.)-.5);a*=.5;f*=2.03
            R[y,x]=s
    return R
@njit(parallel=True,cache=True)
def shadow(Z,m,lx,ly,lz,step,n,bias):
    H,W=Z.shape;R=np.ones((H,W))
    for y in prange(H):
        for x in range(W):
            if not m[y,x]: continue
            o=0.
            for k in range(1,n+1):
                t=step*k*(1+.02*k);xx=int(x+lx*t);yy=int(y-ly*t)
                if xx<0 or yy<0 or xx>=W or yy>=H: break
                if not m[yy,xx]: continue
                d=Z[yy,xx]-(Z[y,x]+lz*t+bias)
                if d>0: o=max(o,min(1.,d/(2.5+.10*t)))
            R[y,x]=1-o
    return R
def nz(n): return n/(np.linalg.norm(n,axis=2,keepdims=True)+1e-9)
def nblur(a,m,s):
    w=G(m.astype(float),s)+1e-6
    return np.dstack([G(a[...,i]*m,s)/w for i in range(a.shape[2])]) if a.ndim==3 else G(a*m,s)/w
def render(S=900,level=.71,yaw=-8,pitch=4,beat=0.,ss=2,flesh='lime',pad=.055):
    W=H=S*ss;q=S*ss/1800. # skala efektów względem 1800 px
    c0=np.array([.020,1.3215,.02]);a=np.radians(yaw);b=np.radians(pitch)
    R=np.array([[1,0,0],[0,np.cos(b),-np.sin(b)],[0,np.sin(b),np.cos(b)]])@np.array([[np.cos(a),0,np.sin(a)],[0,1,0],[-np.sin(a),0,np.cos(a)]])
    O=V.copy();cv=np.zeros(len(V),int);cv[T.ravel()]=np.repeat(C,3)
    O2=O-N*np.where(cv==3,.00015,np.where(cv==4,.00025,0))[:,None]   # naczynia częściowo w tkance
    X=O2
    if beat:
        base=np.array([.005,1.345,.0]);r=X-base;w=np.clip((1.352-X[:,1])/.05,0,1)[:,None]*np.clip((X[:,:1]+.035)/.035,.1,1)*VB
        tw=np.stack([-r[:,2],0*r[:,0],r[:,0]],1)*.05
        X=X+(-r*w*.075+tw*w+np.array([0,.0,.004])*w)*beat
    P=(X-c0)@R.T;Nr=N@R.T;sc=W*(1-2*pad)/.158
    P=np.stack([W/2+P[:,0]*sc,H/2-P[:,1]*sc,P[:,2]*sc],1)
    Z,nb,ob,cb,ib=raster(P,Nr,O,T,C,I,W,H,1.236,1.402,-.0415,.074)
    m=cb>=0;nb=nz(nb);inner=nb[...,2]<-.05;nb[inner]*=-1
    from scipy.ndimage import binary_opening
    thin=inner&(cb==2)&~binary_opening(inner,np.ones((max(3,int(9*q)),)*2));inner&=~thin
    mus=(cb==0)|(cb==1);ves=(cb==2);cor=(cb==3);vei=(cb==4);on=nb@R
    # rzeźba: pęczki włókien, tłuszcz wzdłuż bruzd, naczynia
    ax=np.array([.56,-.70,.44]);ax/=np.linalg.norm(ax)
    big=fbm(ob,m,130.,3,3.);mid=fbm(ob,m,420.,3,9.)
    ow=nz(on+np.dstack([big,mid*.6,-big])*.9)
    f1=fibres(ob,ow,cb,ax,1050.,.0075);f2=fibres(ob,ow,cb,ax,2700.,.0040)
    cm=(cor|vei).astype(float)
    near=np.clip(G(cm,9*q)*2.6,0,1)*.65+np.clip(G(cor.astype(float),30*q)*4.2,0,1)*.75
    fatn=fbm(ob,m,170.,4,21.)
    fat=np.clip((near-.42+fatn*1.7+np.clip((ob[...,1]-1.338)/.05,-.3,.25))/.38,0,1)*(cb==0)
    fat=np.maximum(fat,np.clip((near-.42+fatn*1.4)/.4,0,1)*(cb==1)*.7);fat=nblur(fat,mus,2.6*q)*mus
    lump=fbm(ob,m,800.,3,5.)
    hgt=mus*((big*30+f1*20+f2*13)*(1-.85*fat)+fat*(6.+lump*17))+ves*(f1*3.5+f2*2.+mid*7)+cor*mid*3
    hgt=G(hgt,.8*q)*q*1.5
    gy,gx=np.gradient(hgt);same=G((np.abs(np.roll(ib,1,0)-ib)+np.abs(np.roll(ib,1,1)-ib)>0).astype(float),1.2*q)<.12
    gx=np.clip(gx*same,-1,1);gy=np.clip(gy*same,-1,1)
    n0=nb.copy();vs=nz(nblur(nb,ves,7*q));n0=np.where(ves[...,None],vs,n0)
    ms=nz(nblur(nb,mus,3*q));n0=np.where(mus[...,None],ms,n0)
    n=n0.copy();n[...,0]-=gx;n[...,1]+=gy;n=nz(n)
    nc=n0.copy();nc[...,0]-=gx*.55;nc[...,1]+=gy*.55;nc=nz(nc)
    Zf=np.where(m,Z,Z[m].min()-70*q)
    zc=grey_closing(Zf[::2,::2],size=(max(3,int(11*q)),)*2);zc=np.repeat(np.repeat(zc,2,0),2,1)[:H,:W];Zs=np.where(ves,np.maximum(Zf,np.minimum(zc,Zf+14*q)),Zf)
    ao=np.zeros((H,W))
    for s,k in((4,.45),(12,.75),(34,.85),(80,.5)): ao+=k*np.clip((G(Zs,s*q)-Zs)/(s*q),0,1.3)
    ao=np.exp(-1.0*ao)
    kl=np.array([-.45,.62,.64]);kl/=np.linalg.norm(kl)
    sd=shadow(Zs+hgt*.5,m,kl[0],kl[1],kl[2],2.2*q,60,1.5*q);sd=nblur(sd,m,2.2*q)
    v3=lambda v:np.array(v,float)/np.linalg.norm(v)
    # światło: duży softbox, zimny kontr z prawej, delikatne od dołu
    wrap=lambda v,w:np.clip((n@v3(v)+w)/(1+w),0,1)
    key=wrap(kl,.22)*(.18+.82*sd);fill=wrap((.85,.1,.5),.35);top=wrap((0,1,.15),.3);bot=wrap((0,-1,.4),.3)
    def spec(v,p,nn=nc):
        h=v3(v3(v)+np.array([0,0,1.]));return np.clip(nn@h,0,1)**p
    rough=np.clip(.5+mid*1.6,.15,1)
    s1=(spec(kl,190)*1.05+spec(kl,38)*.24)*(.25+.75*sd)+spec((.8,.45,.5),110)*.42+spec((.35,.9,.6),60)*.14
    fres=np.clip(1-nc[...,2],0,1)**4
    # kolory
    li=np.array([198,241,53])/255.;lin=li**1.7
    lv=(ob[...,1]-1.254+.012*(ob[...,2]-.03)+mid*.006+f1*.010+big*.010)/(1.366-1.254)
    f=np.clip((level-lv)/.045+.5,0,1);f=f*f*(3-2*f)*(cb!=2) if level>0 else np.zeros((H,W))
    F=f[...,None];ft=fat[...,None];var=np.clip(1+big*.7+f1*1.7+f2*1.6,.25,2)[...,None]
    e=lambda *x:np.array(x,float)
    if flesh=='lime':
        g0=e(.235,.235,.245);gd=e(.115,.115,.125)
        l0=lin*.62;ld=lin*e(.24,.34,.35)
        mu=(g0*(1-F)+l0*F)*var;dk=(gd*(1-F)+ld*F)
        t=np.clip(.55-f1*2.4-big*1.1,0,1)[...,None]*.55;mu=mu*(1-t)+dk*t
        fa=e(.40,.40,.39)*(1-F)+e(.66,.78,.30)*F
        ar=e(.36,.36,.37)*(1-F)+lin*1.08*F;ve=e(.13,.13,.15)*(1-F)+lin*e(.20,.30,.5)*F
        gv=e(.135,.137,.148)*(1+mid*.5+f1*.6)[...,None];sssc=e(.34,.34,.34)*(1-F)+e(.40,.52,.10)*F
    else:
        t=np.clip(.55-f1*2.6-big*1.2,0,1)[...,None]*.65
        mu=(e(.27,.036,.028)*(1-t)+e(.085,.010,.014)*t)*F+(e(.20,.185,.185)*(1-t)+e(.085,.078,.08)*t)*(1-F);mu=mu*var
        fa=e(.56,.33,.125)*F+e(.36,.33,.30)*(1-F);ar=e(.30,.27,.265)*(1-F)+lin*1.15*F;ve=e(.14,.12,.13)*(1-F)+e(.10,.035,.065)*F
        gv=np.where((ib==901)[...,None],e(.135,.10,.105),e(.20,.125,.11))*(1+mid*.6+f1*.9)[...,None]
        sssc=e(.30,.27,.27)*(1-F)+e(.55,.12,.08)*F
    alb=np.where(mus[...,None],mu*(1-ft*.9)+fa*ft*.9,0)+np.where(ves[...,None],gv,0)+np.where(cor[...,None],ar,0)+np.where(vei[...,None],ve,0)
    # naczynia przechodzą miękko w tkankę
    ab=np.dstack([nblur(alb[...,i],m,1.8*q) for i in range(3)]);alb=np.where((cor|vei)[...,None],alb*.72+ab*.28,alb)
    amb=(.10+.10*top+.05*bot)
    irr=key*1.55+fill*.40+amb*1.3
    soft=nblur(irr*ao,m,9*q)
    d=(irr*ao)[...,None]*(1-sssc*.55)+soft[...,None]*sssc*.62
    col=alb*d*.56
    wet=np.where(ves,.30,np.where(cor|vei,.62,.62-.18*fat))*(.35+.9*rough)
    aos=ao**1.5
    col+=(s1*wet*.50*aos)[...,None]*e(1.,1.,.98)+(fres*.07*aos)[...,None]*e(.85,.95,1.)
    if level>0:
        ed=np.exp(-((lv-level)/.022)**2)*mus*(level<1);col+=(ed*(.13 if flesh=='lime' else 0)*ao)[...,None]*lin
        if flesh!='lime':
            col+=(np.clip(G(cor*f,7*q),0,1)*mus*.30)[...,None]*lin*.7
    col=np.where(inner[...,None],alb*.10*(1+.5*n[...,1:2]),col)
    col=np.where(m[...,None],np.clip(col,0,None),0)
    lu=col.mean(2);lc=grey_closing(lu,size=(max(3,int(9*q)),)*2);k=np.where(ves,np.clip(lc/(lu+1e-4),1,6),1);k=np.where(ao>.12,k,1);col*=k[...,None]
    bl=np.dstack([G(np.clip(col[...,i]-.75,0,3),6*q) for i in range(3)]);col+=bl*.35
    col=(col*(2.51*col+.03))/(col*(2.43*col+.59)+.14) # filmowa krzywa
    col=np.clip(col,0,1)**(1/2.05)
    fd=np.ones((H,W));st=lambda x:np.clip(x,0,1)**2*(3-2*np.clip(x,0,1))
    fd=st((ob[...,0]+.0415)/.014)*st((.074-ob[...,0])/.024)*st((1.4015-ob[...,1])/.016)*st((ob[...,1]-1.236)/.017)
    al=np.where(ves,fd,m.astype(float));gl=G(f*m,20*q)*(.20 if flesh=='lime' else .0)*(1-m) if level>0 else np.zeros((H,W))
    A=al+gl*(1-al);rgb=(col*al[...,None]+li*gl[...,None])/np.maximum(A,1e-6)[...,None]
    pm=np.dstack([rgb*A[...,None],A]).reshape(S,ss,S,ss,4).mean((1,3));A=pm[...,3:]
    return Image.fromarray((np.clip(np.dstack([np.where(A>0,pm[...,:3]/np.maximum(A,1e-6),0),A]),0,1)*255+.5).astype('u1'))
if __name__=='__main__':
    for n in range(6):
        for name,level in(('grey',0),('lime',1.5)):
            render(864,level,beat=n/5,ss=2,flesh='lime').resize((756,756),3).save(f'{sys.argv[1]}/heart-{name}-{n}.webp',quality=88,alpha_quality=90,method=6)
