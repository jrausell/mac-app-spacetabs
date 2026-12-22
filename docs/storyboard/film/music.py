# Original soundtrack, synthesised with numpy. 100 BPM, beat .6 s.
import numpy as np,wave,os
D=os.path.dirname(os.path.abspath(__file__));SR=48000;T=76.2;N=int(SR*T);mus=np.zeros((N,2));fx=np.zeros((N,2));duck=np.ones(N);rng=np.random.default_rng(3)
def tt(d):return np.arange(int(SR*d))/SR
def add(b,t,x,g=1,pan=0):
    i=int(t*SR);x=x[:max(0,N-i)];b[i:i+len(x),0]+=x*g*min(1,1-pan);b[i:i+len(x),1]+=x*g*min(1,1+pan)
def filt(x,lo=None,hi=None):
    F=np.fft.rfft(x);f=np.fft.rfftfreq(len(x),1/SR)
    if hi:F*=1/(1+(f/hi)**4)
    if lo:F*=1-1/(1+(f/lo)**4)
    return np.fft.irfft(F,len(x))
f0=lambda m:440*2**((m-69)/12)
def kick(p=1):t=tt(.42);return np.sin(2*np.pi*(46*t+34*(1-np.exp(-t*26))/9*2.2))*np.exp(-t*8.5)*p+filt(rng.normal(size=len(t)),2000)*np.exp(-t*260)*.12
def clap():t=tt(.3);n=filt(rng.normal(size=len(t)),900,6500);e=np.exp(-t*20)*.6+sum(np.exp(-np.maximum(t-d,0)*170)*(t>=d) for d in(0,.011,.022));return n*e*.42
def hat(o=0):t=tt(.25 if o else .06);return filt(rng.normal(size=len(t)),7500)*np.exp(-t*(16 if o else 75))
def pluck(m,d=.7,b=1):
    t=tt(d);f=f0(m);return sum(np.sin(2*np.pi*f*k*t+.3*k)*np.exp(-t*(4.5+2.8*k*b))/k**1.25 for k in range(1,8))*(1-np.exp(-t*900))
def bass(m,d=.28):t=tt(d);f=f0(m);x=sum(np.sin(2*np.pi*f*k*t)/k for k in range(1,7));return np.tanh(filt(x,None,520)*1.3)*np.minimum(1,(d-t)*60)*(1-np.exp(-t*300))
def pad(ms,d):
    t=tt(d);x=np.zeros((len(t),2))
    for m in ms:
        for c,dt in((0,-.05),(1,.05)):
            f=f0(m+dt);x[:,c]+=sum(np.sin(2*np.pi*f*k*t+m)/k**1.7 for k in range(1,6))
    return x*(np.minimum(1,t/.12)*np.minimum(1,(d-t)/.12))[:,None]
def whoosh(d,up=True,g=1):
    t=tt(d);n=rng.normal(size=len(t));k=t/d;y=np.zeros(len(t))
    for lo,c in((300,.15),(700,.4),(1500,.65),(3200,.9)):y+=filt(n,lo,lo*2)*np.exp(-((k if up else 1-k)-c)**2/.03)
    return y*(k**1.6 if up else (1-k)**1.6)*g
def pop(p):t=tt(.11);return np.sin(2*np.pi*(p*t+p*.55*(np.exp(-t*50)-1)/-50))*np.exp(-t*42)
def thud(g=1):t=tt(.5);return (np.sin(2*np.pi*(62*t+4*(1-np.exp(-t*30))))*np.exp(-t*10)+filt(rng.normal(size=len(t)),150,1400)*np.exp(-t*38)*.55)*g
def click():t=tt(.05);return filt(rng.normal(size=len(t)),1800,7000)*(np.exp(-t*420)+.6*np.exp(-np.maximum(t-.022,0)*500)*(t>.022))
def boom():t=tt(1.7);return np.tanh((np.sin(2*np.pi*(38*t+7*(1-np.exp(-t*9))))*np.exp(-t*2.6))*1.8)+filt(rng.normal(size=len(t)),400,5000)*np.exp(-t*7)*.25
b=.6;CH=[(57,[69,72,76,79]),(53,[69,72,77,81]),(60,[67,72,76,79]),(55,[67,71,74,79])]  # Am7 F C G
# scene 1-2: sparse, then building
for i in range(15):
    t=i*b
    if t<9:
        ch=CH[int(t//2.4)%4]
        if t>=.6:add(mus,t,kick(),.55)
        if i%2 and t>=1.2:add(mus,t,clap(),.3)
        for h in range(4):
            add(mus,t+h*b/4,hat(),(.05,.025,.045,.025)[h]*(1+t/9),.25)
        for h in(0,1):
            add(mus,t+h*.3,pluck(ch[1][(i*2+h)%4]-12,.5),.13,-.3 if h else .3)
            if t>=2.4:add(mus,t+h*.3,bass(ch[0]-24),.23)
for k in range(8):add(mus,8.4+k*.075,clap(),.06+.02*k)
# groove, one call per beat
LEAD=[76,None,79,None,81,None,79,76,None,74,None,72,74,None,76,None]
def groove(t,j,K=1,C=1,H=1,B=1,PL=1,L=0,busy=0):
    ch=CH[int(round((t-9.6)/.6))//4%4]
    if K:add(mus,t,kick(),.72*K);n=int(.3*SR);q=int(t*SR);duck[q:q+n]*=np.linspace(.35,1,n)
    if C and j%2:add(mus,t,clap(),.42*C)
    if H:
        for h in range(4):add(mus,t+h*b/4,hat(h==2),(.05,.035,.075,.035)[h]*H,.2)
    P=[0,2,1,3,2,1,3,2]
    for h in range(4):
        k=(j*4+h)
        if PL and (busy or k%16 in(0,3,6,8,11,14)):add(mus,t+h*b/4,pluck(ch[1][P[k%8]]+(12 if (j//8)%2 and h==2 else 0),.8,.8),.17*PL*(.6 if busy else 1),(-.35,.35)[h%2])
        if B and k%8 in(0,2,3,5,6):add(mus,t+h*b/4,bass(ch[0]-24+(12 if k%8==5 else 0),.17),.33*B)
    if j%4==0:
        p=pad(ch[1],2.4);q=int(round(t*SR));p=p[:N-q];mus[q:q+len(p)]+=p*.028*duck[q:q+len(p),None]
    if L:
        for h in(0,1):
            m=LEAD[(j*2+h)%16]
            if m:add(mus,t+h*.3,pluck(m,.9,.35)+.5*pluck(m+12,.9,.6),.12*L,.15)
for i in range(16,124):
    t=round(i*b,3);j=i-16
    if t<26.4:groove(t,j)
    elif t<34.2:groove(t,j,C=0 if t<28.8 else 1,B=0 if t<27.5 else 1,H=.7)
    elif t<34.8:groove(t,j,0,0,0,0,0)
    elif t<44.4:groove(t,j,L=1)
    elif t<49.8:groove(t,j,busy=1)
    elif t<51:groove(t,j,0,0,.5,0,.6)
    elif t<57:groove(t,j,K=.9 if j%4 in(1,) or t<51.1 else 0,C=0,H=.8,B=.7,PL=.9,busy=1)
    elif t<57.6:groove(t,j,0,0,0,0,.6)
    elif t<59.4:groove(t,j,L=.8)
    elif t<65.4:groove(t,j,C=1.2,H=1.3,L=.9,busy=1)
    elif t<67.2:groove(t,j,0,0,0,0,.45)
    elif t<74.4:groove(t,j,K=1 if t<70.2 else .75,H=1 if t<70.2 else .5,L=1)
for g0,n in((49.8,14),(56.7,10),(66.45,9)):
    for k in range(n):add(mus,g0+k*.075,clap(),.03+.022*k)
# final chord
for m in(33,45,57,64,69,72,76,81):add(mus,74.4,pluck(m,1.8,.35),.16)
# effects
for i in range(11):add(fx,.6+i*.3,pop(520*2**(([0,3,5,7,10,12,10,7,12,15,17][i])/12)),.20,(-.4,.1,-.5,.4,-.2,.5,-.2,.3,.1,-.5,.2)[i])
for t in(1.2,1.8,2.4,3.0):add(fx,t,thud(),.62)
add(fx,3.0,boom(),.30);add(fx,3.9,whoosh(1.55),.75);add(fx,5.42,thud(),.4)
for t in(5.7,6.3,6.9,7.5,8.1):add(fx,t,click(),.5)
for t in(6.6,7.2,7.8):add(fx,t,thud(),.6)
add(fx,9.3,click(),.9);add(fx,9.32,pop(880),.25);add(fx,9.6,boom(),.55);add(fx,9.6,whoosh(.5,False),.5)
for d,p in((.45,-.5),(.6,-.4),(.75,.4)):add(fx,9.6+d,pop(700),.22,p);add(fx,9.6+d,click(),.35,p)
for t,p in((12,-.4),(12.6,-.4),(13.2,.35)):add(fx,t,thud(),.75,p*.4);add(fx,t,pop(300),.3,p)
add(fx,14.5,whoosh(.55),.4);add(fx,15.55,whoosh(1.2,False),.7)
add(fx,16.8,thud(),.7);add(fx,18.6,whoosh(.5),.6);add(fx,19.2,thud(),.95)
for t,p in((19.4,.4),(19.55,0),(19.68,.2)):add(fx,t,pop(420),.24,p);add(fx,t,click(),.3,p)
add(fx,21.15,whoosh(.4),.5);add(fx,21.6,thud(),.95,.2);add(fx,22.7,whoosh(.45),.6,.3);add(fx,23.05,click(),.6,.3)
for k,m in enumerate((76,79,84)):add(fx,22.98+k*.07,pluck(m,.9,.5),.13,.3)
def mt(t,g=.7,p=0):add(fx,t,thud(),g,p)
# new window and drop
add(fx,25.8,whoosh(1.7),.7);mt(27.55,.4);add(fx,28.05,whoosh(.6,False),.4);mt(28.8);add(fx,29.4,pop(620),.35);mt(31.2);add(fx,31.2,click(),.6);add(fx,31.3,whoosh(1.0),.3,.2)
mt(32.4,.95);add(fx,32.4,boom(),.3);add(fx,32.42,click(),.7)
for k,m in enumerate((72,76,81)):add(fx,32.45+k*.08,pluck(m,.9,.5),.13)
# tabs
add(fx,33.75,whoosh(.6),.6);mt(34.35,1);add(fx,34.35,boom(),.4)
for k,t in enumerate((35.4,36,36.6,37.2,38.4,39,39.6,40.8,41.4,42,42.3,42.6,42.9,43.2,43.5,43.8)):add(fx,t,click(),.8,(-.2,.2)[k%2]);add(fx,t,pop((660,740,830,740)[k%4]),.17,(-.2,.2)[k%2])
for t in(37.8,40.2,42):mt(t,.7)
# other monitor
add(fx,44.4,whoosh(.7),.5);mt(45);mt(46.5);add(fx,46.6,whoosh(1.3),.45,.3);mt(48,1,.2);add(fx,48,boom(),.35)
for k,m in enumerate((74,79,83)):add(fx,48.05+k*.08,pluck(m,.9,.5),.13,.3)
# focus and carousel
add(fx,49.65,whoosh(.6),.5);mt(50.25,1);add(fx,50.95,click(),.6);add(fx,51,boom(),.55);add(fx,51,whoosh(.6,False),.5)
for k,t in enumerate((52.2,52.8,53.4,54,54.6,54.9,55.2,55.5)):add(fx,t,click(),.55);add(fx,t-.03,whoosh(.32,False),.5,(-.4,.4)[k%2]);add(fx,t,pop(500+45*k),.18)
mt(52.2,.6);mt(54,.7);mt(57.6,.95);add(fx,57.55,click(),.7);add(fx,57.6,whoosh(.55,False),.6)
for k,m in enumerate((81,76,72,69)):add(fx,57.65+k*.07,pluck(m,.9,.5),.12)
# burst
for t in(59.4,60.6,61.8,63,64.2):mt(t,1);add(fx,t,boom(),.26);add(fx,t-.18,whoosh(.2),.4)
for k in range(6):add(fx,60.76+k*.09,click(),.35)
for t in(62.1,62.55):add(fx,t,whoosh(.35,False),.5)
for k,t in enumerate((63,63.3,63.6,63.9)):add(fx,t,pop((520,660,780,520)[k]),.28)
for k in range(4):add(fx,64.2+k*.06,pop(380+60*k),.2)
mt(64.86,.8);add(fx,64.86,click(),.7)
# close
add(fx,65.4,whoosh(1.7,False),.7);mt(67.2,1.1);add(fx,67.2,boom(),.65);add(fx,67.15,click(),.9,.4)
add(fx,70.0,whoosh(.6),.5);mt(70.5,.6);mt(70.8,.9);add(fx,72,pop(700),.25);add(fx,74.4,boom(),.4)
x=mus*np.minimum(1,.55+.45*(np.arange(N)/SR>9.6))[:,None]*1.0+fx*.8
d=int(.27*SR);w=np.zeros_like(x);w[d:]=x[:-d][:,::-1]*.10;x+=w
x*=np.minimum(1,np.maximum(0,75.6-np.arange(N)/SR)/.6)[:,None];x=np.tanh(x*1.15);x*=.89/np.abs(x).max()
o=wave.open(D+'/music.wav','wb');o.setnchannels(2);o.setsampwidth(2);o.setframerate(SR);o.writeframes((x*32767).astype('<i2').tobytes());print('ok')
