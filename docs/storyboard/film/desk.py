import bpy,math,sys,random,os
from mathutils import Vector,Matrix,Quaternion,Euler
D=os.path.dirname(os.path.abspath(__file__));A=sys.argv[sys.argv.index('--')+1:]
ENG,FRAMES,OUT=A[0],A[1],A[2];SAMP=int(A[3]) if len(A)>3 else 48;PCT=int(A[4]) if len(A)>4 else 100
bpy.ops.wm.read_factory_settings(use_empty=True);sc=bpy.context.scene;random.seed(4)
def srgb(h):
    c=[int(h[i:i+2],16)/255 for i in (1,3,5)];return [x/12.92 if x<=.04045 else ((x+.055)/1.055)**2.4 for x in c]+[1]
def mat(n,col,rough=.5,metal=0,**k):
    m=bpy.data.materials.new(n);m.use_nodes=True;b=m.node_tree.nodes['Principled BSDF'];b.inputs['Base Color'].default_value=srgb(col) if isinstance(col,str) else col
    b.inputs['Roughness'].default_value=rough;b.inputs['Metallic'].default_value=metal
    for a,v in k.items():b.inputs[a].default_value=v
    return m
def obj(me,name,m,par=None,loc=(0,0,0)):
    o=bpy.data.objects.new(name,me);sc.collection.objects.link(o)
    if m:me.materials.append(m)
    o.parent=par;o.location=loc;return o
def empty(n,loc=(0,0,0),par=None):
    o=bpy.data.objects.new(n,None);sc.collection.objects.link(o);o.location=loc;o.parent=par;return o
def rbox(n,x,y,z,r,b,m,par=None,loc=(0,0,0),axis='z'):
    """rounded slab: x*y footprint with corner radius r, height z, soft edge b"""
    vs=[]
    for cx,cy,a0 in((x/2-r,y/2-r,0),(-x/2+r,y/2-r,90),(-x/2+r,-y/2+r,180),(x/2-r,-y/2+r,270)):
        for i in range(9):
            a=math.radians(a0+i*11.25);vs.append((cx+r*math.cos(a),cy+r*math.sin(a)))
    N=len(vs);V=[(p[0],p[1],-z/2) for p in vs]+[(p[0],p[1],z/2) for p in vs];F=[list(range(N))[::-1],list(range(N,2*N))]+[(i,(i+1)%N,N+(i+1)%N,N+i) for i in range(N)]
    if axis=='y':V=[(a,-c,bb) for a,bb,c in V]
    me=bpy.data.meshes.new(n);me.from_pydata(V,[],F);me.update();o=obj(me,n,m,par,loc)
    if b:
        q=o.modifiers.new('b','BEVEL');q.width=b;q.segments=3;q.limit_method='ANGLE';q.angle_limit=math.radians(50)
    for p in me.polygons:p.use_smooth=True
    w=o.modifiers.new('w','WEIGHTED_NORMAL');w.keep_sharp=True
    return o
def lathe(n,pts,m,par=None,loc=(0,0,0),seg=48):
    V=[];F=[];L=len(pts)
    for i in range(seg):
        a=2*math.pi*i/seg
        for r,z in pts:V.append((r*math.cos(a),r*math.sin(a),z))
    for i in range(seg):
        for j in range(L-1):
            a=i*L+j;c=((i+1)%seg)*L+j;F.append((a,c,c+1,a+1))
    me=bpy.data.meshes.new(n);me.from_pydata(V,[],F);me.update()
    for p in me.polygons:p.use_smooth=True
    return obj(me,n,m,par,loc)
def tube(n,pts,r,m,par=None,loc=(0,0,0)):
    c=bpy.data.curves.new(n,'CURVE');c.dimensions='3D';c.bevel_depth=r;c.bevel_resolution=6;s=c.splines.new('POLY');s.points.add(len(pts)-1)
    for p,q in zip(s.points,pts):p.co=(*q,1)
    c.use_fill_caps=True;return obj(c,n,m,par,loc)
def plane(n,w,h,m,par=None,loc=(0,0,0)):
    """vertical plane facing -y"""
    me=bpy.data.meshes.new(n);me.from_pydata([(-w/2,0,-h/2),(w/2,0,-h/2),(w/2,0,h/2),(-w/2,0,h/2)],[],[(0,1,2,3)]);u=me.uv_layers.new()
    for i,c in enumerate(((0,0),(1,0),(1,1),(0,1))):u.data[i].uv=c
    return obj(me,n,m,par,loc)
def screen(n,path,seq=False):
    m=bpy.data.materials.new(n);m.use_nodes=True;t=m.node_tree;t.nodes.clear();im=bpy.data.images.load(path);x=t.nodes.new('ShaderNodeTexImage');x.image=im;x.extension='EXTEND'
    if seq:im.source='SEQUENCE';u=x.image_user;u.use_auto_refresh=True;u.frame_duration=5000;u.frame_start=1;u.frame_offset=0
    e=t.nodes.new('ShaderNodeEmission');o=t.nodes.new('ShaderNodeOutputMaterial');t.links.new(x.outputs[0],e.inputs[0]);t.links.new(e.outputs[0],o.inputs[0]);m['user']=1;return m
# ---------- materials
wall=mat('wall','#f0d9c6',.95);alu=mat('alu','#c9ccd3',.32,.85);alud=mat('alud','#9da1ab',.35,.85);blk=mat('blk','#0c0d11',.25);key=mat('key','#17181d',.55)
cream=mat('cream','#fbf3e6',.35);blue=mat('blue','#2c4bd8',.4);orange=mat('orange','#ff6a3d',.35);navy=mat('navy','#22234a',.5);leaf=mat('leaf','#3f9a5b',.45);leaf2=mat('leaf2','#2f7d4c',.45);soil=mat('soil','#4a3024',.9);coffee=mat('coffee','#3a1d10',.12);paper=mat('paper','#fffaf0',.8);yel=mat('yel','#ffc23d',.5)
bulb=mat('bulb','#fff1c9',.4,0);bulb.node_tree.nodes['Principled BSDF'].inputs['Emission Color'].default_value=srgb('#ffdf9a');bulb.node_tree.nodes['Principled BSDF'].inputs['Emission Strength'].default_value=2.2
wood=mat('wood','#d9a06a',.42);t=wood.node_tree;b=t.nodes['Principled BSDF'];tc=t.nodes.new('ShaderNodeTexCoord');mp=t.nodes.new('ShaderNodeMapping');mp.inputs['Scale'].default_value=(.22,2.6,1);nz=t.nodes.new('ShaderNodeTexNoise');nz.inputs['Scale'].default_value=2.4;nz.inputs['Detail'].default_value=8;nz.inputs['Distortion'].default_value=.7
rp=t.nodes.new('ShaderNodeValToRGB');rp.color_ramp.elements[0].position=.32;rp.color_ramp.elements[0].color=srgb('#b97a48');rp.color_ramp.elements[1].position=.68;rp.color_ramp.elements[1].color=srgb('#e2b181')
t.links.new(tc.outputs['Object'],mp.inputs[0]);t.links.new(mp.outputs[0],nz.inputs[0]);t.links.new(nz.outputs[0],rp.inputs[0]);t.links.new(rp.outputs[0],b.inputs['Base Color'])
# ---------- room
WY=4.6
rbox('desk',30,8.6,.35,.2,.06,wood,None,(0,.2,-.175))
w=plane('wall',60,40,wall,None,(0,WY,4))
# ---------- props
def leafmesh(L,Wd,m,par,rot,loc):
    V=[];F=[];n=10
    for i in range(n+1):
        s=i/n;hw=Wd*math.sin(math.pi*min(1,s*.93+.05))**.8;z=L*(s-.45*s*s);x=L*.62*s*s
        V+=[(x,-hw,z+.12*hw),(x,0,z),(x,hw,z+.12*hw)]
    for i in range(n):
        for j in(0,1):a=i*3+j;F.append((a,a+1,a+4,a+3))
    me=bpy.data.meshes.new('leaf');me.from_pydata(V,[],F);me.update()
    for p in me.polygons:p.use_smooth=True
    o=obj(me,'leaf',m,par,loc);o.rotation_euler=rot;o.modifiers.new('s','SUBSURF').render_levels=1;return o
plant=empty('plant',(-5.6,2.4,0));lathe('pot',[(0,0),(.55,0),(.6,.04),(.74,1.12),(.72,1.18),(.64,1.18),(.62,1.05),(0,1.05)],cream,plant);lathe('soil',[(0,1.06),(.63,1.06)],soil,plant)
for i in range(17):
    a=i*2.4;leafmesh(1.7+random.random()*1.3,.26+random.random()*.12,leaf if i%2 else leaf2,plant,(random.uniform(-.1,.1),random.uniform(-.35,.25),a),(.12*math.cos(a),.12*math.sin(a),1.05))
mug=empty('mug',(2.75,-.75,0));lathe('m',[(0,0),(.33,0),(.38,.04),(.39,.86),(.37,.88),(.345,.86),(.34,.1),(0,.08)],orange,mug);lathe('c',[(0,.74),(.345,.74)],coffee,mug)
tube('h',[(.36+.27*math.sin(math.pi*i/12),0,.70-.5*i/12) for i in range(13)],.045,orange,mug);mug.rotation_euler.z=-.5
lamp=empty('lamp',(6.15,2.3,0));lathe('lb',[(0,0),(.72,0),(.74,.05),(.7,.12),(0,.12)],navy,lamp);J=[(0,0,.1),(.55,0,2.3),(-1.0,-.35,4.0)];tube('arm',J,.055,navy,lamp)
for j in J[1:]:
    o=lathe('jt',[(0,-.1),(.1,-.08),(.12,0),(.1,.08),(0,.1)],navy,lamp,j,20);o.rotation_euler.x=1.57
hd=empty('hd',J[2],lamp);hd.rotation_euler=(-.25,.62,0);lathe('sh',[(.0,.32),(.16,.32),(.2,.2),(.64,-.62),(.61,-.62),(.17,.17),(0,.2)],orange,hd);lathe('bu',[(0,-.55),(.14,-.5),(.2,-.36),(.14,-.2),(0,-.1)],bulb,hd)
books=empty('books',(-3.55,1.7,0));z=0
for (bw,bd,bh,m,r) in((1.7,1.2,.2,blue,.05),(1.55,1.1,.16,cream,-.08),(1.35,1.0,.22,orange,.12)):
    o=rbox('bk',bw,bd,bh,.03,.015,m,books,(0,0,z+bh/2));o.rotation_euler.z=r;p=rbox('pg',bw-.03,bd-.03,bh-.07,.02,0,paper,o,(.03,-.02,0));z+=bh
note=empty('note',(-2.9,-1.35,0));o=rbox('nb',1.15,1.6,.09,.08,.02,navy,note,(0,0,.045));rbox('np',1.08,1.53,.02,.07,0,paper,note,(0,0,.1));note.rotation_euler.z=.22
o=tube('pen',[(-.55,0,0),(.45,0,0)],.04,yel,note,(.1,-.1,.15));o.rotation_euler.z=1.0
# ---------- MacBook
def rounded_screen(n,w,h,m,par,loc):return plane(n,w,h,m,par,loc)
SW,SH=3.02,3.02*10/16
mac=empty('mac');rbox('base',3.16,2.24,.11,.13,.03,alu,mac,(0,0,.075));rbox('kbd',2.78,1.02,.01,.05,0,blk,mac,(0,.38,.129));rbox('pad',1.32,.78,.008,.05,.002,alud,mac,(0,-.62,.131))
for r in range(6):
    n=14;y=.80-r*.168
    if r==5:
        x=-1.36
        for kw in(.17,.17,.17,.22,.98,.22,.17,.17,.17):rbox('k',kw-.02,.145,.022,.025,.006,key,mac,(x+kw/2,y,.142));x+=kw+.024
    else:
        for i in range(n):rbox('k',.172,.145,.022,.025,.006,key,mac,(-1.36+.097+i*.1945,y,.142))
for x in(-1.2,1.2):
    for y in(-.8,.8):lathe('ft',[(0,0),(.09,0),(.09,.03)],blk,mac,(x,y,0),20)
lid=empty('lid',(0,1.10,.13),mac);TILT=math.radians(14);lid.rotation_euler.x=-TILT
rbox('lidb',3.16,2.08,.045,.13,.018,alu,lid,(0,.012,1.05),'y');rbox('glass',3.12,2.04,.006,.12,0,blk,lid,(0,-.0125,1.05),'y')
mscr=screen('macscr',D+'/ui/l0001.png',True);scr=rounded_screen('scr',SW,SH,mscr,lid,(0,-.0175,1.06))
# ---------- monitors
def monitor(n,cz,mats):
    root=empty(n);rbox('foot',2.1,1.7,.07,.18,.02,alu,root,(0,.35,.035));rbox('pole',1.5,.09,cz+.5,.04,.02,alu,root,(0,.85,(cz+.5)/2))
    rbox('arm',.8,.7,.8,.08,.03,alud,root,(0,.5,cz));head=empty(n+'h',(0,.12,cz),root);rbox('hb',6.2,3.6,.2,.12,.05,alu,head,(0,.03,0),'y');rbox('hg',6.14,3.54,.01,.1,0,blk,head,(0,-.075,0),'y');return root,head
m1,h1=monitor('m1',2.9,None);s1=plane('s1',5.97,5.97*9/16,screen('main',D+'/r3d/main.png'),h1,(0,-.085,0));s1c=plane('s1c',5.97,5.97*9/16,screen('main3',D+'/r3d/main3.png'),h1,(0,-.085,0));s1b=plane('s1b',5.97,5.97*9/16,screen('main2',D+'/r3d/main2.png'),h1,(0,-.085,0))
m2,h2=monitor('m2',3.4,None);s2=plane('s2',5.97*9/16,5.97,screen('tall',D+'/r3d/tall.png'),h2,(0,-.085,0));s2.rotation_euler.y=-math.pi/2;s2c=plane('s2c',5.97*9/16,5.97,screen('tall3',D+'/r3d/tall3.png'),h2,(0,-.085,0));s2c.rotation_euler.y=-math.pi/2   # upright once the head turns +90
mini=empty('mini');rbox('mb',1.27,1.27,.5,.26,.03,alu,mini,(0,0,.28));rbox('mf',1.0,1.0,.06,.2,0,blk,mini,(0,0,.03))
for x in(-.32,-.18):rbox('pt',.075,.03,.03,.012,0,blk,mini,(x,-.63,.24))
led=mat('led','#ffffff',.5);led.node_tree.nodes['Principled BSDF'].inputs['Emission Color'].default_value=(1,1,1,1);led.node_tree.nodes['Principled BSDF'].inputs['Emission Strength'].default_value=3;rbox('ld',.03,.01,.03,.01,0,led,mini,(.45,-.636,.24))
kb=empty('kb');rbox('kbb',2.8,1.12,.08,.09,.025,alu,kb,(0,0,.05));white=mat('white','#f6f6f8',.5)
for r in range(5):
    if r==4:
        x=-1.32
        for kw in(.2,.2,.2,.24,.94,.24,.2,.2,.13):rbox('k',kw-.02,.18,.03,.03,.008,white,kb,(x+kw/2,-.40,.1));x+=kw+.013
    else:
        for i in range(13):rbox('k',.185,.18,.03,.03,.008,white,kb,(-1.32+.1+i*.2035,.42-r*.205,.1))
mouse=empty('mouse');o=rbox('mo',.6,1.08,.2,.29,.09,white,mouse,(0,0,.11))
# ---------- 3D words
def word(n,wd,loc,side,gradient=False):
    im=bpy.data.images.load(D+f'/words/{n}.png');g=empty('w_'+n,loc)
    def wm(col):
        m=bpy.data.materials.new(n);m.use_nodes=True;t=m.node_tree;b=t.nodes['Principled BSDF'];x=t.nodes.new('ShaderNodeTexImage');x.image=im;t.links.new(x.outputs[1],b.inputs['Alpha']);b.inputs['Roughness'].default_value=.6
        if col:b.inputs['Base Color'].default_value=srgb(col)
        else:
            t.links.new(x.outputs[0],b.inputs['Base Color'])
            if n=='open':t.links.new(x.outputs[0],b.inputs['Emission Color']);b.inputs['Emission Strength'].default_value=.38
        return m
    f=wm(None);s=wm(side)
    for i in range(12):plane('wp',wd,wd/3,f if i==0 else s,g,(0,i*.028,0))
    return g
WZ=3.5;words={'too':word('too',8.4,(0,3.0,WZ),'#ff6a3d'),'many':word('many',8.8,(0,3.0,WZ),'#ff6a3d'),'messy':word('messy',8.8,(0,3.0,WZ),'#ff6a3d'),'windows':word('windows',9.2,(0,3.0,WZ),'#22234a'),
 'macbook':word('macbook',9.6,(0,3.0,WZ+.15),'#ff6a3d'),'mini':word('mini',12.5,(0,3.2,6.2),'#ff6a3d'),'more':word('more',13,(-.2,3.2,7.85),'#22234a'),'open':word('open',13.6,(-.1,3.2,7.85),'#ff6a3d')}
SHOW={'too':(1.2,1.8),'many':(1.8,2.4),'messy':(2.4,3.0),'windows':(3.0,6),'macbook':(16.8,19.08),'mini':(19.2,21.42),'more':(21.6,26.9),'open':(67.2,99)}
# ---------- light: sun through a window
sun=bpy.data.lights.new('sun','SUN');sun.energy=3.6;sun.angle=math.radians(.65);sun.color=(1,.87,.70);so=bpy.data.objects.new('sun',sun);sc.collection.objects.link(so);sd=Vector((.62,.62,-.50)).normalized();so.rotation_euler=sd.to_track_quat('-Z','Y').to_euler()
fr=empty('window');fr.location=Vector((0,WY,4.2))-sd*48;fr.rotation_euler=sd.to_track_quat('Y','Z').to_euler()
def bar(w,h,x,z):o=rbox('g',w,.1,h,.02,0,wall,fr,(x,0,z));o.visible_camera=False;return o
for x in(-9.1,-5.5,-1.9,1.9,5.5,9.1):bar(.34,12,x,0)
for z_ in(-3.9,-.4,3.1):bar(18.6,.30,0,z_)
bar(40,30,0,18.2);bar(40,30,0,-19);bar(30,60,24,0);bar(30,60,-24,0)
AR=[]
def area(loc,to,size,e,col):
    l=bpy.data.lights.new('a','AREA');l.energy=e;l.size=size;l.color=col;AR.append((l,e));o=bpy.data.objects.new('a',l);sc.collection.objects.link(o);o.location=loc;o.rotation_euler=(Vector(to)-Vector(loc)).to_track_quat('-Z','Y').to_euler()
area((-9,-9,10),(0,1,1),9,620,(1,.93,.86));area((11,-6,7),(0,1,1),7,260,(.80,.86,1))
wd=bpy.data.worlds.new('w');sc.world=wd;wd.use_nodes=True;wd.node_tree.nodes['Background'].inputs[0].default_value=(.80,.84,1,1);wd.node_tree.nodes['Background'].inputs[1].default_value=.42
LS=bpy.data.lights.new('ls','POINT');LS.energy=0;LS.color=(1,.72,.38);LS.shadow_soft_size=.25;lo=bpy.data.objects.new('ls',LS);sc.collection.objects.link(lo);lo.parent=hd;lo.location=(0,0,-.75)
def dusk(on,lampk):
    sun.color=(1,.50,.24) if on else (1,.87,.70);sun.energy=2.7 if on else 3.6
    for (l,e),q in zip(AR,(.20,.75)):l.energy=e*(q if on else 1)
    AR[1][0].color=(.50,.60,1) if on else (.80,.86,1);bg=wd.node_tree.nodes['Background'].inputs;bg[0].default_value=(.42,.46,.95,1) if on else (.80,.84,1,1);bg[1].default_value=.30 if on else .42
    bulb.node_tree.nodes['Principled BSDF'].inputs['Emission Strength'].default_value=(.15+5*lampk) if on else 2.2;LS.energy=420*lampk if on else 0
# ---------- camera
cam=bpy.data.cameras.new('c');cam.angle=math.radians(38);co=bpy.data.objects.new('c',cam);sc.collection.objects.link(co);sc.camera=co;cam.dof.use_dof=False
bpy.context.view_layer.update();SM=scr.matrix_world.copy();SC=SM.translation.copy();SN=(SM.to_3x3()@Vector((0,-1,0))).normalized();SD=(SW/2)/math.tan(cam.angle/2)
cl=lambda x:max(0,min(1,x));P=lambda t,a,d:cl((t-a)/d);io=lambda x:4*x**3 if x<.5 else 1-(-2*x+2)**3/2;mixf=lambda a,b,k:a+(b-a)*k
out4=lambda x:1-(1-x)**4
def spring(x,z=.55,w=15):
    if x<=0:return 0
    q=math.sqrt(1-z*z);return 1-math.exp(-z*w*x)*(math.cos(w*q*x)+z/q*math.sin(w*q*x))
def cam_pose(aim,dr,dist):
    p=aim+dr.normalized()*dist;co.location=p;co.rotation_euler=(aim-p).to_track_quat('-Z','Y').to_euler()
def between(aimA,dirA,dA,k,kd=None):
    """k=0 room view, k=1 exactly filling the frame with the laptop screen"""
    cam_pose(aimA.lerp(SC,k),dirA.normalized().slerp(SN,k),math.exp(mixf(math.log(dA),math.log(SD),k)))
def vis(o,v):
    o.hide_render=not v
    for c in o.children_recursive:c.hide_render=not v
def between_main(aimA,dirA,dA,k):
    bpy.context.view_layer.update();C=s1.matrix_world.translation.copy();D1=(5.97/2)/math.tan(cam.angle/2);cam_pose(aimA.lerp(C,k),dirA.normalized().slerp(Vector((0,-1,0)),k),math.exp(mixf(math.log(dA),math.log(D1),k)))
def pose(f):
    t=f/30;T=t;END=t>=65;dusk(END,io(P(T,67.15,.25)))
    for n,g in words.items():
        a,b=SHOW[n];v=a<=t<b;vis(g,v)
        if v:s=spring(t-a,.5,19);g.scale=[mixf(.5,1,s)]*3;g.location.y=3.0-1.6*(1-min(1,s));g.rotation_euler.y=math.radians({'many':2,'messy':-3}.get(n,0))
    if END:t=25.8
    B=t>=15.6;sw=t>=19.05
    vis(mac,not sw);mac.location=(0,0,0)
    for g in(m1,m2,mini,kb,mouse):vis(g,False)
    if not B:
        k=io(P(t,3.45,1.95));ang=mixf(-.34,-.10,P(t,0,4.2));d=Vector((math.sin(ang),-math.cos(ang),mixf(.30,.22,P(t,0,4.2))));between(Vector((0,1.0,1.97)),d,mixf(14.2,13.0,P(t,0,4.2)),k)
        return
    if t<19.05:
        o=P(t,18.72,.33);mac.location=(-13*o**2.2,0,0)
    else:
        l=spring(t-19.08,.62,14);vis(m1,True);m1.location=(mixf(0,-2.35,io(P(t,21.2,.6))),1.0,7.5*(1-min(1.0,l)) if t<19.3 else max(0,.0));sq=spring(t-19.22,.35,20)-1 if t>19.22 else 0;m1.scale=(1,1,1+.03*sq if t<20.4 else 1)
        q=spring(t-19.35,.6,14);vis(mini,t>19.35);mini.scale=[max(.001,q)]*3;mini.location=(mixf(4.15,-6.3,0),-.1,0)
        q=spring(t-19.5,.75,12);vis(kb,t>19.5);kb.location=(mixf(0,-1.6,io(P(t,21.2,.6))),-1.55-3.5*(1-q),0);vis(mouse,t>19.6);q=spring(t-19.6,.75,12);mouse.location=(mixf(2.05,.45,io(P(t,21.2,.6))),-1.55-3.5*(1-q),0)
        s1.hide_render=t>=22.9;s1b.hide_render=t<22.9 or END;s1c.hide_render=not END
        if t>=21.42:
            vis(m2,True);l=spring(t-21.42,.62,14);m2.location=(mixf(4.05,3.05,io(P(t,22.7,.6))),1.0,7.5*(1-min(1,l)) if t<21.62 else 0);r=spring(t-22.75,.68,9.5);h2.rotation_euler.y=math.pi/2*r;h2.location.z=3.4+.42*math.sin(math.pi*P(t,22.7,.55));s2.hide_render=t<22.95 or END;s2c.hide_render=not END
        mini.location=(mixf(4.15,5.55,io(P(t,21.15,.35))),mixf(-.1,-1.15,io(P(t,21.15,.35))),0)
    vis(mug,True);mug.location=(2.75+9*P(t,18.72,.33)**2.2,-.75,0) if t<19.1 else (mixf(-13,-6.6,out4(P(t,19.3,.6))),-.9,0)
    lamp.location=(mixf(6.15,7.9,io(P(t,18.9,.6))),2.3,0);plant.location=(mixf(-5.6,-7.6,io(P(t,18.9,.6))),2.4,0);books.location=(mixf(-3.55,-6.0,io(P(t,18.9,.5))),1.7,0);vis(note,t<18.95 or t>0);note.location=(mixf(-2.9,-4.6,io(P(t,18.9,.5))),-1.35-.3*P(t,18.9,.5),0)
    k=1-io(P(t,15.6,1.5));aim=Vector((0,1.0,1.97));d0=13.4;a=.12
    g=io(P(t,18.8,1.1));aim=aim.lerp(Vector((0,1.0,3.2)),g);d0=mixf(d0,22.5,g);h=io(P(t,21.2,.9));aim=aim.lerp(Vector((-.1,1,3.98)),h);d0=mixf(d0,26.5,h);a=mixf(.12,.02,g)-.16*P(t,21.2,5.2);d0-=1.0*P(t,23.4,3)
    dv=Vector((math.sin(a),-math.cos(a),.17))
    if END:between_main(aim,Vector((.05-.012*(T-67),-1,.17)),25.2-.16*(T-67),1-io(P(T,65.4,1.8)))
    elif T>25.7:between_main(aim,dv,d0,io(P(T,25.8,1.8)))
    else:between(aim,dv,d0,k)
# ---------- render
r=sc.render;r.resolution_x=1920;r.resolution_y=1080;r.resolution_percentage=PCT;r.fps=30;r.image_settings.file_format='PNG';sc.view_settings.view_transform='Standard';sc.view_settings.look='None'
if ENG=='cycles':
    r.engine='CYCLES';p=bpy.context.preferences.addons['cycles'].preferences;p.compute_device_type='METAL';p.get_devices()
    for d in p.devices:d.use=d.type=='METAL'
    sc.cycles.device='GPU';sc.cycles.samples=SAMP;sc.cycles.use_adaptive_sampling=True;sc.cycles.adaptive_threshold=.04;sc.cycles.use_denoising=True;sc.cycles.denoiser='OPENIMAGEDENOISE';sc.cycles.denoising_use_gpu=True;sc.cycles.max_bounces=5;sc.cycles.diffuse_bounces=3;sc.cycles.transparent_max_bounces=30;r.use_persistent_data=True
else:
    r.engine='BLENDER_EEVEE';e=sc.eevee;e.taa_render_samples=SAMP;e.use_raytracing=True;e.use_shadows=True
fs=[]
for q in FRAMES.split(','):
    if '-' in q:
        a,b=q.split('-');b,st=(b.split(':')+['1'])[:2];fs+=range(int(a),int(b)+1,int(st))
    else:fs.append(int(q))
import time,subprocess
if 'plate' in A:
    for o in sc.objects:o.hide_render=o.type in('MESH','CURVE') and o.name.split('.')[0] not in('wall','g')
    leaves=[o for o in sc.objects if o.name.startswith('leaf')]
    for o in leaves:o.hide_render=False
    cam_pose(Vector((0,WY,3.9)),Vector((0,-1,0)),13.5);r.filepath=D+'/r3d/wall.png';bpy.ops.render.render(write_still=True);sys.exit()
for f in fs:
    sq=f if (1<=f<=162 or 468<=f<=474) else (1 if f<1 else 474)
    mscr.node_tree.nodes['Image Texture'].image_user.frame_offset=sq-f if f>0 else 0
    p=f'{D}/{OUT}/{f:04d}.png'
    if os.path.exists(p) and PCT==100 and 'force' not in A:continue
    sc.frame_set(f);t0=time.time()
    if any(a<=f<=b for a,b in((562,584),(634,652),(680,700),(774,822),(1968,2010))) and PCT==100:
        NS=18 if 562<=f<=580 or 638<=f<=649 else 5
        for i in range(NS):pose(f+((i+.5)/NS-.5)*.6);r.filepath=f'{D}/test/mb{i}.png';bpy.ops.render.render(write_still=True)
        subprocess.run(['ffmpeg','-v','error','-y','-start_number','0','-i',f'{D}/test/mb%d.png','-vf',f'tmix=frames={NS},select=eq(n\\,{NS-1})','-frames:v','1',p],check=True)
    else:pose(f);r.filepath=p;bpy.ops.render.render(write_still=True)
    print('FRAME',f,round(time.time()-t0,2),flush=True)
