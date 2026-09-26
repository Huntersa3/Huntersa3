#!/usr/bin/env python3
"""Author ASPI FOLIE's original toy geometry without external assets.

All positions and rotations are local. Cylinders use Roblox's local X axis;
Euler rotations are degrees, composed Rx * Ry * Rz. The same manifest drives
the Roblox models, GLB files and rendered catalog, so previews match delivery.
Run: python tools/generate_models.py
"""
from pathlib import Path
import json
import math

ROOT = Path(__file__).resolve().parents[1]
DESIGN = json.loads((ROOT / 'design/assets.json').read_text(encoding='utf-8'))
ASSETS = {a['id']: a for a in DESIGN['assets']}
OUT = ROOT / 'assets3d'

NAVY=(24,40,58); MINT=(51,214,190); CORAL=(246,115,100); GOLD=(251,193,66)
CREAM=(255,239,204); WHITE=(247,249,245); INK=(32,47,61); BLUE=(76,160,235)
PURPLE=(156,110,224); PINK=(242,149,200); GREEN=(100,191,126); METAL=(132,155,165)
BROWN=(152,100,64); ORANGE=(251,151,66); CYAN=(117,227,235); RED=(221,72,82)
PALETTE=[MINT,CORAL,BLUE,GOLD,PURPLE,PINK]

def rounded(values): return [round(float(v),5) for v in values]
def radians(degrees): return degrees*math.pi/180

def right_triangle(m,name,corner,leg_end,tip,thickness,color):
    """An exact filled right-triangle prism, using a native WedgePart.

    Native wedge's right corner is (Y=-half_height, Z=+half_depth).
    Building its orthonormal axes avoids ambiguous hand-written Euler angles.
    """
    a=[leg_end[i]-corner[i] for i in range(3)]
    b=[corner[i]-tip[i] for i in range(3)]
    height=math.sqrt(sum(v*v for v in a));depth=math.sqrt(sum(v*v for v in b))
    yaxis=[v/height for v in a];zaxis=[v/depth for v in b]
    assert abs(sum(yaxis[i]*zaxis[i] for i in range(3)))<1e-6
    xaxis=[yaxis[1]*zaxis[2]-yaxis[2]*zaxis[1],yaxis[2]*zaxis[0]-yaxis[0]*zaxis[2],yaxis[0]*zaxis[1]-yaxis[1]*zaxis[0]]
    ry=math.asin(max(-1,min(1,zaxis[0])))
    if abs(math.cos(ry))>1e-8:
        rx=math.atan2(-zaxis[1],zaxis[2]);rz=math.atan2(-yaxis[0],xaxis[0])
    else:
        rx=math.atan2(yaxis[2],yaxis[1]);rz=0
    rotation=tuple(math.degrees(v) for v in (rx,ry,rz))
    position=tuple((leg_end[i]+tip[i])/2 for i in range(3))
    return m.wedge(name,(thickness,height,depth),position,color,rotation)

class Model:
    def __init__(self, ident, name=None, category='Objects'):
        self.id=ident
        self.name=name or ASSETS[ident]['name_fr']
        self.category=category
        self.parts=[]
    def part(self,name,shape,size,position=(0,0,0),color=MINT,rotation=(0,0,0),material='SmoothPlastic',transparency=0):
        assert shape in ('box','sphere','cylinder','wedge')
        assert all(s>0 for s in size), (self.id,name,size)
        self.parts.append(dict(name=name,shape=shape,size=rounded(size),position=rounded(position),rotation=rounded(rotation),color=list(color),material=material,transparency=transparency))
        return self
    def box(self,n,s,p=(0,0,0),c=MINT,r=(0,0,0),mat='SmoothPlastic'): return self.part(n,'box',s,p,c,r,mat)
    def ball(self,n,s,p=(0,0,0),c=MINT,mat='SmoothPlastic',alpha=0):
        if isinstance(s,(int,float)):s=(s,s,s)
        return self.part(n,'sphere',s,p,c,material=mat,transparency=alpha)
    def cyl(self,n,diam,height,p=(0,0,0),c=MINT,axis='y',r=None,mat='SmoothPlastic'):
        if r is None:r={'x':(0,0,0),'y':(0,0,90),'z':(0,90,0)}[axis]
        return self.part(n,'cylinder',(height,diam,diam),p,c,r,mat)
    def wedge(self,n,s,p=(0,0,0),c=MINT,r=(0,0,0)):return self.part(n,'wedge',s,p,c,r)
    def ring(self,n,radius,thickness,y=0,c=GOLD,count=12,plane='xz'):
        # Rounded toy torus, with overlap between adjacent beads.
        for i in range(count):
            t=2*math.pi*i/count
            if plane=='xz':p=(radius*math.cos(t),y,radius*math.sin(t))
            elif plane=='xy':p=(radius*math.cos(t),radius*math.sin(t)+y,0)
            else:p=(0,radius*math.cos(t)+y,radius*math.sin(t))
            self.ball(n+str(i+1),thickness*2,p,c)
        return self
    def rod(self,n,a,b,width,c=MINT,mat='SmoothPlastic'):
        dx,dy,dz=[b[i]-a[i] for i in range(3)]
        length=math.sqrt(dx*dx+dy*dy+dz*dz)
        # Ry * Rz sends local X onto the segment direction.
        yaw=math.degrees(math.atan2(-dz,dx))
        roll=math.degrees(math.asin(max(-1,min(1,dy/length))))
        return self.cyl(n,width,length,tuple((a[i]+b[i])/2 for i in range(3)),c,r=(0,yaw,roll),mat=mat)
    def face(self,y=0,z=-.5,spacing=.27,scale=1):
        for side in (-1,1):
            self.ball('EyeWhite'+str(side),(.22*scale,.24*scale,.10*scale),(side*spacing,y,z),WHITE)
            self.ball('Eye'+str(side),(.10*scale,.13*scale,.07*scale),(side*spacing,y,z-.05*scale),INK)
        self.box('Smile',(.24*scale,.045*scale,.055*scale),(0,y-.20*scale,z-.012),INK)
        return self
    def translated(self,delta,start=0):
        for p in self.parts[start:]:p['position']=rounded(p['position'][i]+delta[i] for i in range(3))
        return self
    def scale(self,factor):
        for p in self.parts:
            p['position']=rounded(v*factor for v in p['position']);p['size']=rounded(v*factor for v in p['size'])
        return self
    def data(self):return dict(id=self.id,name=self.name,category=self.category,parts=self.parts)

def crown(m,y=1.0,scale=1,c=GOLD):
    m.cyl('CrownBand',.85*scale,.18*scale,(0,y,0),c)
    for i in range(5):
        a=2*math.pi*i/5
        p=(.36*scale*math.cos(a),y+.23*scale,.36*scale*math.sin(a))
        m.box('CrownPoint'+str(i),(.16*scale,.42*scale,.16*scale),p,c,r=(0,-i*72,0))
        m.ball('CrownJewel'+str(i),.14*scale,(p[0],p[1]+.23*scale,p[2]),CORAL if i%2 else CYAN)
    return m

def star(m,n='Star',y=0,c=GOLD,size=1):
    # Exact five-point silhouette in the XZ plane. Each arm consists of two
    # joined right triangles; the center disc is fully inside the star outline.
    inner=.43*size;outer=1.0*size;thickness=.22*size
    m.cyl(n+'Center',inner*2,thickness,(0,y,0),c)
    for i in range(5):
        angle=radians(i*72)
        tip=(outer*math.sin(angle),y,outer*math.cos(angle))
        corner=(inner*math.cos(radians(36))*math.sin(angle),y,inner*math.cos(radians(36))*math.cos(angle))
        for side in (-1,1):
            base=(inner*math.sin(angle+side*radians(36)),y,inner*math.cos(angle+side*radians(36)))
            right_triangle(m,n+'Point'+str(i)+'Side'+str(side),corner,base,tip,thickness,c)
    return m

def gem(m,c=BLUE,height=1.35,width=1.25,center=(0,.2,0),prefix='Gem'):
    # Four triangular facets fill one coherent diamond-shaped prism. This
    # stylised jewel deliberately uses native wedges, with no floating corners.
    x,y,z=center
    for sx,sy,shade in [(-1,1,1.07),(1,1,.97),(-1,-1,.86),(1,-1,.76)]:
        tint=tuple(min(255,round(v*shade)) for v in c)
        right_triangle(m,prefix+'Facet'+str(sx)+str(sy),(x,y,z),(x+sx*width*.5,y,z),(x,y+sy*height*.5,z),width*.58,tint)
    m.box(prefix+'Glimmer',(.06,height*.19,.025),(x-width*.13,y+height*.20,z-width*.30),WHITE,(0,0,-28))
    return m

def popcorn(m,royal=False):
    m.ball('Kernel',(.95,.82,.95),(0,0,0),(248,222,159))
    for i,(p,s) in enumerate([((-.35,.26,-.1),.73),((.26,.35,-.20),.88),((.38,-.08,.25),.69),((-.20,.08,.38),.77),((0,.60,.15),.66)]):
        m.ball('Puff'+str(i),s,p,CREAM)
    for i,p in enumerate([(-.12,-.14,-.42),(.40,.1,-.2),(-.4,.1,.22)]):m.ball('Toast'+str(i),(.17,.22,.12),p,ORANGE)
    if royal:crown(m,1.04,.8);m.box('Ribbon',(.8,.14,.1),(0,-.32,-.38),CORAL)
    return m

def spoon(m,banquet=False):
    c=GOLD if banquet else METAL
    m.ball('SpoonBowl',(.86,.20,1.05),(0,.08,-.56),c,'Metal')
    m.ball('BowlInset',(.64,.07,.74),(0,.19,-.58),CREAM if banquet else NAVY)
    m.box('BentHandle',(.22,.18,1.05),(.02,.17,.37),c,(-8,0,-9),'Metal')
    m.ball('HandleEnd',(.38,.20,.40),(.1,.30,.98),c,'Metal')
    if banquet:
        gem(m,PURPLE,.4,.4,(.1,.4,.9),'RoyalGem')
        for i in range(3):m.ball('HandlePearl'+str(i),.14,(0,.30,.05+i*.22),WHITE)
    return m

def duck(m,royal=False,astral=False):
    c=PURPLE if astral else GOLD
    m.ball('DuckBody',(1.45,1.0,1.45),(0,.15,.1),c)
    m.ball('DuckHead',.95,(0,.79,-.40),c)
    m.ball('Beak',(.66,.24,.50),(0,.70,-.91),CORAL if astral else ORANGE)
    m.ball('LeftWing',(.29,.62,.82),(-.65,.25,.07),PINK if astral else ORANGE)
    m.ball('RightWing',(.29,.62,.82),(.65,.25,.07),PINK if astral else ORANGE)
    m.wedge('Tail',(.5,.45,.5),(0,.52,.76),c,(0,180,0))
    for s in (-1,1):m.ball('Eye'+str(s),.12,(s*.30,.94,-.73),INK)
    if royal:crown(m,1.29,.76)
    if astral:
        m.ring('AstralRing',1.1,.10,.05,CYAN,12)
        star(m,'HaloStar',1.65,CREAM,.43)
        for s in (-1,1):m.ball('Cheek'+str(s),.14,(s*.36,.70,-.71),CYAN)
    return m

def hexnut(m,c=METAL,scale=1,offset=(0,0,0),prefix='Nut'):
    for i in range(6):
        t=radians(i*60)
        p=(offset[0]+.58*scale*math.cos(t),offset[1],offset[2]+.58*scale*math.sin(t))
        m.box(prefix+'Side'+str(i),(.75*scale,.45*scale,.28*scale),p,c,(0,-i*60+90,0),'Metal')
    return m

def robot(m,disco=False):
    c=PURPLE if disco else MINT
    m.ball('WeightedBase',(1.5,1.15,1.2),(0,-.10,0),c)
    m.box('RobotHead',(1.2,.80,.80),(0,.74,-.05),GOLD if disco else CREAM)
    m.box('Visor',(1.00,.35,.12),(0,.82,-.51),NAVY)
    for side in (-1,1):
        m.ball('Eye'+str(side),.17,(side*.27,.85,-.59),CYAN,'Neon')
        m.ball('Arm'+str(side),(.34,.70,.35),(side*.86,.14,0),CORAL)
    m.cyl('Antenna',.1,.35,(0,1.33,0),METAL)
    m.ball('AntennaTip',.25,(0,1.56,0),CORAL if not disco else PINK,'Neon' if disco else 'SmoothPlastic')
    m.cyl('BellyDial',.4,.08,(0,.0,-.63),GOLD,axis='z')
    if disco:
        for row in range(2):
            for col in range(4):m.box('DiscoTile%d%d'%(row,col),(.19,.16,.06),((col-1.5)*.24,.52+row*.28,-.515),PALETTE[(row+col)%6])
        for side in (-1,1):m.box('DiscoBoot'+str(side),(.45,.25,.55),(side*.42,-.60,-.13),WHITE)
    return m

def battery(m,thunder=False):
    m.cyl('Cell',1.05,1.50,(0,0,0),PURPLE if thunder else BLUE)
    for y in (-.77,.77):m.cyl('MetalCap'+str(y),1.10,.15,(0,y,0),GOLD if thunder else METAL,mat='Metal')
    m.cyl('PositiveContact',.47,.21,(0,.92,0),GOLD,mat='Metal')
    m.box('Label',(.64,.79,.11),(0,0,-.50),CREAM)
    m.box('PlusVertical',(.11,.39,.055),(0,.14,-.585),CORAL)
    m.box('PlusHorizontal',(.38,.11,.06),(0,.14,-.590),CORAL)
    if thunder:
        for i,(x,y,a) in enumerate([(-.09,.42,-22),(.08,.08,22),(-.03,-.29,-22)]):m.box('Lightning'+str(i),(.21,.43,.12),(x,y,-.68),GOLD,(0,0,a),'Neon')
        for side in (-1,1):m.cyl('Electrode'+str(side),.2,1.10,(side*.70,0,0),METAL)
    return m

def cloud(m,offset=(0,0,0),c=WHITE,scale=1,prefix='Cloud'):
    pts=[(-.60,0,0,.90),(0,.22,0,1.17),(.60,.01,0,.90),(-.30,-.19,0,.92),(.32,-.18,0,.88)]
    for i,(x,y,z,s) in enumerate(pts):m.ball(prefix+str(i),(s*scale,s*.65*scale,.82*scale),tuple(offset[j]+(x,y,z)[j]*scale for j in range(3)),c)
    return m

def heart(m,c=CORAL,center=(0,.1,0),prefix='Heart'):
    x,y,z=center
    m.ball(prefix+'Left',(.88,.88,.57),(x-.33,y+.23,z),c)
    m.ball(prefix+'Right',(.88,.88,.57),(x+.33,y+.23,z),c)
    m.box(prefix+'Point',(.82,.82,.54),(x,y-.15,z),c,(0,0,45))
    return m

def planet(m,ring=True):
    m.ball('Planet',1.35,(0,0,0),PURPLE)
    m.ball('CloudPatch',(.83,.22,.66),(-.25,.59,-.20),MINT)
    m.ball('CloudPatch2',(.42,.36,.67),(.54,-.15,-.15),PINK)
    if ring:m.ring('Orbit',1.03,.12,-.03,GOLD,16)
    return m

def rocket(m):
    m.cyl('RocketBody',.80,1.40,(0,.20,0),CREAM)
    m.ball('Nose',(.80,.85,.80),(0,1.13,0),CORAL)
    m.cyl('Engine',.60,.3,(0,-.65,0),NAVY)
    m.cyl('PortholeRim',.47,.12,(0,.43,-.39),GOLD,axis='z')
    m.ball('Porthole',(.34,.34,.14),(0,.43,-.48),BLUE,'Glass',.15)
    for i in range(3):
        t=radians(i*120)
        m.wedge('Fin'+str(i),(.28,.79,.67),(.50*math.sin(t),-.32,.50*math.cos(t)),MINT,(0,i*120,0))
    m.ball('Flame',(0.46,.67,.46),(0,-1.12,0),ORANGE,'Neon')
    return m

def dino(m,prism=False):
    body=CYAN if prism else GREEN
    m.ball('CreatureBody',(1.23,1.06,1.66),(0,.22,.13),body)
    m.ball('CreatureHead',(.94,.88,.92),(0,.87,-.55),body)
    m.ball('Snout',(.8,.40,.72),(0,.67,-1.05),PINK if prism else CREAM)
    for side in (-1,1):
        m.ball('Eye'+str(side),.15,(side*.36,1.04,-.86),INK)
        m.ball('Foot'+str(side),(.43,.33,.64),(side*.48,-.36,-.26),CORAL if prism else GOLD)
        m.ball('Arm'+str(side),(.30,.35,.48),(side*.65,.25,-.40),body)
    m.wedge('Tail',(.43,.74,1.20),(0,.24,1.15),body,(0,180,0))
    for i in range(4):m.wedge('BackSpine'+str(i),(.26,.43,.35),(0,.83-i*.10,-.05+i*.39),PALETTE[i] if prism else GOLD)
    if prism:
        for side in (-1,1):m.wedge('PrismHorn'+str(side),(.24,.42,.20),(side*.32,1.49,-.54),PURPLE)
        gem(m,PINK,.32,.32,(0,.61,-1.28),'NoseJewel')
    else:
        for side in (-1,1):
            m.wedge('Wing'+str(side),(.65,.77,.32),(side*.83,.62,.16),CORAL,(0,0,-side*30))
            for z in (-.35,.6):m.cyl('Wheel'+str(side)+str(z),.47,.20,(side*.67,-.46,z),NAVY,axis='x')
    return m

MODELS=[]
def add(m):
    cap=32 if m.id.startswith(('OBJ_C','OBJ_U')) else 48 if m.category=='Objects' else 60
    assert len(m.parts)<=cap,(m.id,len(m.parts),cap)
    assert len(m.parts)>0
    assert len({p['name'] for p in m.parts})==len(m.parts),('duplicate part name',m.id)
    MODELS.append(m.data())

def collectibles():
    add(popcorn(Model('OBJ_C01')))
    m=Model('OBJ_C02');m.cyl('Cookie',1.5,.32,c=BROWN);m.cyl('BakedTop',1.44,.09,(0,.2,0),ORANGE)
    for i,(x,z) in enumerate([(-.36,-.23),(.1,-.43),(.40,.1),(-.22,.35),(.07,.10)]):m.ball('Chocolate'+str(i),(.21,.11,.21),(x,.27,z),NAVY)
    m.wedge('BrokenEdge',(.45,.32,.30),(.59,0,.32),CREAM,(0,30,0));add(m)
    m=Model('OBJ_C03');m.box('Brick',(1.5,.57,1.0),c=CORAL)
    for x in (-.43,.43):
        for z in (-.25,.25):m.cyl('Stud'+str(x)+str(z),.35,.21,(x,.39,z),GOLD)
    add(m);add(duck(Model('OBJ_C04')));add(hexnut(Model('OBJ_C05')))
    m=Model('OBJ_C06');m.cyl('Thread',.97,1.0,c=PINK)
    for y in (-.61,.61):m.cyl('SpoolRim'+str(y),1.4,.2,(0,y,0),CREAM)
    for i in range(5):m.cyl('ThreadRidge'+str(i),1.01,.045,(0,-.40+i*.20,0),CORAL)
    m.rod('LooseThread',(.40,-.35,0),(1,-.5,.3),.10,PINK);add(m)
    m=Model('OBJ_C07');m.ball('RolledSock',(1.27,.86,.94),c=BLUE);m.cyl('Cuff',.82,.32,(.50,.11,0),WHITE,axis='x')
    m.cyl('CuffHole',.52,.06,(.685,.11,0),NAVY,axis='x');m.ball('FoldedToe',(.7,.54,.55),(-.63,-.09,.02),CORAL)
    for x in (-.2,.08):m.cyl('SockStripe'+str(x),.9,.12,(x,0,0),MINT,axis='x')
    add(m)
    m=Model('OBJ_C08');m.cyl('CoinEdge',1.35,.22,c=ORANGE);m.cyl('CoinFace',1.16,.04,(0,.14,0),GOLD);star(m,y=.20,c=CREAM,size=.70);add(m)
    m=Model('OBJ_C09');m.cyl('BoltShaft',.44,1.30,c=METAL);m.cyl('BoltHead',.91,.29,(0,.8,0),BLUE)
    for y in (-.5,-.25,0,.25,.5):m.cyl('Thread'+str(y),.59,.07,(0,y,0),CYAN)
    m.box('HeadSlot',(.58,.04,.10),(0,.97,0),NAVY);add(m)
    m=Model('OBJ_C10');m.ball('MoonRock',(1.36,1.10,1.15),c=(163,176,194))
    for i,(p,s) in enumerate([((-.35,.44,-.13),.33),((.38,.38,.1),.27),((.1,.17,-.53),.31)]):m.ball('Crater'+str(i),(s,.12,s),p,NAVY)
    m.box('MoonShine',(.28,.07,.34),(-.21,.56,.22),CREAM,(0,20,0));add(m)

    m=Model('OBJ_U01');m.ball('LowerShell',(1.55,.47,1.40),(0,-.21,0),PINK);m.cyl('Cream',1.36,.21,c=CREAM);m.ball('UpperShell',(1.55,.55,1.40),(0,.27,0),PINK)
    for i in range(8):
        a=i*math.pi/4;m.ball('RuffledEdge'+str(i),.22,(.62*math.cos(a),.08,.57*math.sin(a)),CORAL)
    add(m);add(spoon(Model('OBJ_U02')))
    m=Model('OBJ_U03');m.box('RubberDie',(1.26,1.26,1.26),c=CORAL)
    for i,(x,z) in enumerate([(-.32,-.32),(.32,.32),(0,0)]):m.cyl('TopPip'+str(i),.19,.035,(x,.65,z),CREAM)
    for i,x in enumerate((-.32,.32)):
        for j,y in enumerate((-.32,.32)):m.ball('FrontPip'+str(i)+str(j),(.18,.18,.045),(x,y,-.65),CREAM)
    for y in (-.30,0,.30):m.cyl('SidePip'+str(y),.17,.035,(.65,y,0),CREAM,axis='x')
    add(m);add(robot(Model('OBJ_U04')))
    m=Model('OBJ_U05');m.box('WrenchStem',(.33,.30,1.37),(0,0,.18),METAL);m.box('WrenchGrip',(.49,.39,.69),(0,0,.56),MINT)
    for side in (-1,1):m.box('Jaw'+str(side),(.34,.35,.62),(side*.34,0,-.77),METAL,(0,-side*15,0))
    m.box('JawBase',(.88,.35,.25),(0,0,-.49),METAL)
    for i in range(5):m.cyl('SpringRing'+str(i),.50,.05,(0,0,.20+i*.13),GOLD,axis='z')
    add(m)
    m=Model('OBJ_U06')
    for i in range(7):
        a=math.pi*i/6;m.box('MagnetArc'+str(i),(.34,.31,.37),(.57*math.cos(a),0,.57*math.sin(a)),CORAL,(0,-i*30,0))
    for side in (-1,1):m.box('MagnetLeg'+str(side),(.33,.31,.76),(side*.57,0,-.31),CORAL);m.box('Pole'+str(side),(.35,.33,.25),(side*.57,0,-.80),WHITE)
    add(m)
    m=Model('OBJ_U07');cloud(m,c=CREAM);m.face(.05,-.44,.27,.75);add(m)
    m=Model('OBJ_U08');m.ball('Pearl',1.25,c=CREAM);m.ball('PearlGlow',(.43,.26,.23),(-.31,.40,-.46),WHITE);m.ball('IridescentPatch',(.68,.38,.12),(.2,-.28,-.52),PINK);m.ring('VelvetSetting',.57,.10,-.48,MINT,8);add(m)
    add(battery(Model('OBJ_U09')))
    m=Model('OBJ_U10');star(m,c=CORAL,size=1.4);m.ball('FoamDimple',.13,(-.1,.15,.10),CREAM);m.ball('FoamDimple2',.10,(.2,.15,-.2),PINK);add(m)

    m=Model('OBJ_R01');gem(m,RED,.90,.85,(-.4,-.03,0),'CherryA');gem(m,CORAL,.90,.85,(.4,-.03,0),'CherryB')
    m.rod('StemA',(-.4,.51,0),(0,1.1,0),.12,GREEN);m.rod('StemB',(.4,.51,0),(0,1.1,0),.12,GREEN);m.ball('Leaf',(.7,.12,.32),(.34,1.03,0),MINT);add(m)
    m=Model('OBJ_R02');m.ring('Dough',.59,.34,0,ORANGE,12);m.ring('Icing',.59,.24,.22,PINK,12)
    for i in range(10):
        a=i*math.pi/5;m.box('Sprinkle'+str(i),(.08,.07,.20),(.64*math.cos(a),.46,.64*math.sin(a)),PALETTE[i%6],(0,i*39,0))
    add(m)
    m=Model('OBJ_R03');m.ball('GalaxyMarble',1.50,c=PURPLE)
    for i,(p,s) in enumerate([((-.26,.54,-.35),.17),((.40,.35,-.47),.11),((-.4,-.3,-.52),.15),((.30,-.52,-.25),.12)]):m.ball('Star'+str(i),s,p,CREAM,'Neon')
    for i in range(7):
        a=-.6+i*.20;m.ball('Nebula'+str(i),(.30,.16,.11),(.60*math.sin(a),.5-i*.13,-.64),CYAN)
    add(m);add(rocket(Model('OBJ_R04')))
    m=Model('OBJ_R05');m.cyl('GearFace',1.22,.28,c=GOLD);m.cyl('CenterHub',.47,.38,c=ORANGE);m.cyl('AxleHole',.23,.02,(0,.21,0),NAVY)
    for i in range(12):
        a=radians(i*30);m.box('Tooth'+str(i),(.30,.30,.34),(.71*math.cos(a),0,.71*math.sin(a)),GOLD,(0,-i*30,0))
    add(m)
    m=Model('OBJ_R06');m.ball('CandyBulb',(1.10,1.18,1.10),(0,.36,0),PINK);m.cyl('BulbNeck',.54,.38,(0,-.30,0),CREAM)
    for i in range(4):m.cyl('ScrewThread'+str(i),.62,.10,(0,-.40-i*.12,0),METAL,mat='Metal')
    m.ball('Shine',(.28,.42,.12),(-.26,.62,-.46),WHITE);m.cyl('Contact',.35,.13,(0,-.92,0),GOLD);add(m)
    m=Model('OBJ_R07');m.box('RemoteBody',(.85,.34,1.83),c=NAVY);m.box('TopScreen',(.60,.055,.47),(0,.20,-.52),CYAN)
    for row in range(3):
        for col in range(2):m.cyl('Button%d%d'%(row,col),.20,.10,((col-.5)*.35,.22,-.07+row*.35),PALETTE[(row+col)%6])
    m.box('Infrared',(.43,.18,.09),(0,0,-.96),CORAL);add(m)
    add(gem(Model('OBJ_R08'),BLUE))
    m=Model('OBJ_R09');gem(m,CYAN,.95,.90,(0,0,-.5),'Comet')
    for i in range(4):m.wedge('CometTail'+str(i),(.24,.28,1.3-i*.13),((i-1.5)*.24,.02,.45+i*.08),[GOLD,CORAL,PINK,PURPLE][i],(0,i*6-9,0))
    add(m)
    m=Model('OBJ_R10');m.box('StarMap',(1.65,.13,1.25),c=CREAM);m.box('MapFace',(1.46,.035,1.08),(0,.09,0),NAVY)
    points=[(-.55,-.28),(-.15,.14),(.20,-.30),(.53,.22)]
    for i,(x,z) in enumerate(points):m.ball('MapStar'+str(i),.14,(x,.15,z),GOLD,'Neon')
    for i in range(3):m.rod('Constellation'+str(i),(points[i][0],.13,points[i][1]),(points[i+1][0],.13,points[i+1][1]),.035,CYAN)
    m.cyl('MapScrollLeft',.22,1.42,(-.82,.03,0),ORANGE,axis='z');m.cyl('MapScrollRight',.22,1.42,(.82,.03,0),ORANGE,axis='z');add(m)

    m=Model('OBJ_E01');m.box('Waffle',(1.55,.35,1.45),c=ORANGE)
    for x in (-.56,-.18,.18,.56):m.box('GridX'+str(x),(.10,.08,1.4),(x,.22,0),GOLD)
    for z in (-.52,-.17,.17,.52):m.box('GridZ'+str(z),(1.5,.08,.10),(0,.22,z),GOLD)
    m.box('Butter',(.43,.17,.42),(-.38,.34,-.30),CREAM,(0,15,0));crown(m,.37,.70);add(m)
    m=Model('OBJ_E02')
    for i in range(5):m.cyl('ConeTier'+str(i),.38+i*.17,.26,(0,-.62+i*.22,0),ORANGE)
    m.ball('LavaIceCream',(1.35,.87,1.35),(0,.76,0),CORAL)
    for i in range(5):
        a=i*2*math.pi/5;m.ball('LavaDrip'+str(i),(.22,.55,.22),(.46*math.cos(a),.40,.46*math.sin(a)),GOLD,'Neon')
    m.ball('HotCherry',.38,(0,1.34,0),RED);add(m)
    add(dino(Model('OBJ_E03')))
    m=Model('OBJ_E04')
    for x in (-.40,.40):
        for y in (-.40,.40):m.box('Horizontal'+str(x)+str(y),(1.20,.26,.26),(0,y,x),PALETTE[(int(x>0)+int(y>0))%6])
    for y in (-.4,.4):
        for z in (-.4,.4):m.box('Vertical'+str(y)+str(z),(.26,1.2,.26),(y,0,z),PALETTE[2+int(y>0)])
    for x in (-.4,.4):
        for y in (-.4,.4):m.box('Depth'+str(x)+str(y),(.26,.26,1.2),(x,y,0),GOLD)
    m.ball('FloatingCore',.38,c=WHITE,mat='Neon');add(m)
    m=Model('OBJ_E05');heart(m);m.cyl('HeartGear',.61,.10,(0,.2,-.34),GOLD,axis='z')
    for i in range(6):
        a=radians(i*60);m.box('GearTooth'+str(i),(.17,.19,.14),(.35*math.cos(a),.2+.35*math.sin(a),-.36),GOLD,(0,0,i*60))
    m.rod('PipeL',(-.45,.55,0),(-.85,.80,0),.20,METAL);m.rod('PipeR',(.45,.55,0),(.72,.94,0),.20,METAL);m.ball('Gauge',.18,(0,.20,-.47),CYAN,'Neon');add(m)
    add(battery(Model('OBJ_E06'),True))
    m=Model('OBJ_E07');m.cyl('LampStand',1.05,.16,(0,-.65,0),MINT);m.cyl('Stem',.43,1.06,(0,-.03,0),CREAM);m.ball('MushroomCap',(1.73,.81,1.62),(0,.58,0),CORAL)
    for i,(x,y,z) in enumerate([(-.42,.79,-.31),(.23,.92,-.2),(.50,.70,.24),(-.22,.90,.34)]):m.ball('CapSpot'+str(i),(.3,.12,.29),(x,y,z),CREAM)
    m.cyl('UnderGlow',1.36,.07,(0,.27,0),GOLD,mat='Neon');m.rod('PullChain',(.57,.28,0),(.57,-.35,0),.05,METAL);m.ball('PullTip',.15,(.57,-.40,0),GOLD);add(m)
    m=Model('OBJ_E08');gem(m,BLUE,1.3,1.2);crown(m,.90,.8);add(m)
    add(planet(Model('OBJ_E09')))
    m=Model('OBJ_E10');m.cyl('CompassCase',1.55,.26,c=GOLD,mat='Metal');m.cyl('CompassFace',1.34,.04,(0,.16,0),NAVY);m.box('NorthNeedle',(.17,.06,.66),(0,.22,-.22),CORAL,(0,20,0));m.box('SouthNeedle',(.17,.06,.66),(0,.22,.22),CREAM,(0,20,0));m.ball('NeedleHub',.17,(0,.25,0),GOLD)
    for i in range(8):
        a=radians(i*45);m.box('DirectionMark'+str(i),(.09,.03,.15),(.54*math.sin(a),.2,.54*math.cos(a)),CYAN,(0,i*45,0))
    m.ring('LanyardEye',.21,.07,0,GOLD,6).translated((0,0,1.0),start=len(m.parts)-6);add(m)

    add(popcorn(Model('OBJ_L01'),True));add(spoon(Model('OBJ_L02'),True));add(duck(Model('OBJ_L03'),True));add(robot(Model('OBJ_L04'),True))
    m=Model('OBJ_L05');m.ring('KeyBow',.41,.14,.0,GOLD,10).translated((0,0,-.72));m.box('KeyShaft',(.25,.26,1.44),(0,0,.35),GOLD,mat='Metal')
    for i in range(3):m.box('KeyTooth'+str(i),(.47,.28,.20),(.24,0,.64+i*.26),GOLD)
    gem(m,CYAN,.35,.35,(0,.15,-.72),'KeyGem');add(m)
    m=Model('OBJ_L06');m.box('EngineBlock',(1.12,.91,1.17),c=GOLD,mat='Metal');m.cyl('Turbine',.87,.43,(0,.13,-.77),NAVY,axis='z');m.cyl('FanHub',.28,.08,(0,.13,-1.02),MINT,axis='z')
    for i in range(6):
        a=radians(i*60);m.box('FanBlade'+str(i),(.15,.43,.06),(.24*math.sin(a),.13+.24*math.cos(a),-1.025),CREAM,(0,0,-i*60))
    for side in (-1,1):
        m.cyl('Exhaust'+str(side),.26,.86,(side*.74,.12,.05),METAL)
        m.cyl('ExhaustLip'+str(side),.36,.11,(side*.74,.58,.05),NAVY)
    m.box('EngineMount',(1.47,.20,1.10),(0,-.58,0),CORAL);add(m)
    m=Model('OBJ_L07');cloud(m,(0,.54,.4),WHITE,1.1,'Back');m.ball('Seat',(1.45,.40,1.12),(0,-.11,-.03),MINT)
    for side in (-1,1):m.ball('Armrest'+str(side),(.40,.45,1.04),(side*.69,.06,-.04),CREAM)
    for x in (-.47,.47):
        for z in (-.35,.38):m.cyl('ChairLeg'+str(x)+str(z),.20,.49,(x,-.49,z),GOLD)
    add(m)
    m=Model('OBJ_L08');gem(m,GOLD,1.47,1.23)
    for i in range(8):
        a=radians(i*45);m.box('SunRay'+str(i),(.14,.37,.15),(1*math.sin(a),.13+1*math.cos(a),0),ORANGE,(0,0,-i*45))
    add(m)
    m=Model('OBJ_L09');m.box('SatelliteBody',(.76,.83,.80),c=CREAM);m.cyl('Thruster',.41,.27,(0,-.56,0),CORAL)
    for side in (-1,1):
        m.rod('PanelArm'+str(side),(side*.35,0,0),(side*1.2,0,0),.10,METAL)
        m.box('Panel'+str(side),(.82,.07,1.13),(side*1.1,0,0),NAVY)
        for row in range(3):
            for col in range(2):m.box('SolarCell%d%d%d'%(side,row,col),(.30,.025,.25),(side*1.1+(col-.5)*.36,.057,(row-1)*.32),BLUE)
    m.ball('Dish',(.83,.21,.83),(0,.63,0),GOLD);m.rod('Antenna',(0,.64,0),(0,1.02,0),.07,METAL);m.ball('AntennaTip',.14,(0,1.08,0),CORAL);add(m)
    m=Model('OBJ_L10')
    for i,(p,h,w,c) in enumerate([((-.53,-.1,.08),1.05,.61,CYAN),((0,.17,0),1.8,.80,PINK),((.55,-.09,.1),1.15,.61,PURPLE)]):gem(m,c,h,w,p,'Crystal'+str(i))
    m.cyl('CrystalBase',1.49,.19,(0,-.84,0),NAVY);add(m)

    m=Model('OBJ_M01');star(m,y=0,c=ORANGE,size=1.65);star(m,'SugarStar',.20,CREAM,1.25)
    for i in range(5):
        a=radians(i*72);m.ball('Candy'+str(i),.16,(.45*math.sin(a),.4,.45*math.cos(a)),PALETTE[i])
    m.box('CrunchFace',(.2,.08,.04),(0,.03,-.60),BROWN);add(m)
    m=Model('OBJ_M02');m.cyl('CakePlate',1.78,.14,(0,-.88,0),GOLD)
    for i,(diam,y,c) in enumerate([(1.50,-.46,CREAM),(1.12,.18,PINK),(.75,.77,MINT)]):
        m.cyl('FloatingCake'+str(i),diam,.38,(0,y,0),c)
        m.cyl('Frosting'+str(i),diam+.04,.10,(0,y+.23,0),WHITE)
        for j in range(5):
            a=j*2*math.pi/5;m.ball('CakeDot%d%d'%(i,j),.14,(diam*.46*math.cos(a),y,diam*.46*math.sin(a)),CORAL)
    m.cyl('Candle',.13,.40,(0,1.25,0),CORAL);m.ball('CandleFlame',(.18,.28,.18),(0,1.58,0),GOLD,'Neon');add(m)
    add(duck(Model('OBJ_M03'),astral=True));add(dino(Model('OBJ_M04'),True))
    m=Model('OBJ_M05');heart(m,MINT);m.cyl('HeartChamber',.63,.15,(0,.11,-.40),NAVY,axis='z');m.ball('EnergyCore',.36,(0,.11,-.54),GOLD,'Neon')
    for side in (-1,1):
        m.rod('Hose'+str(side),(side*.51,.6,0),(side*.90,1.0,0),.25,NAVY)
        m.cyl('HoseCollar'+str(side),.38,.2,(side*.90,1.05,0),CORAL)
    for i in range(8):
        a=radians(i*45);m.ball('EnergyOrb'+str(i),.12,(.53*math.sin(a),.11+.53*math.cos(a),-.43),CYAN,'Neon')
    m.box('HeartNameplate',(.59,.14,.07),(0,-.46,-.46),CREAM);add(m)
    m=Model('OBJ_M06');hexnut(m,GOLD,1.0,(-.43,0,0),'InfinityA');hexnut(m,CYAN,1.0,(.43,.17,0),'InfinityB');m.ball('IntersectGlow',.38,(0,.25,0),WHITE,'Neon');add(m)
    m=Model('OBJ_M07');crown(m,.10,1.65)
    for i in range(7):
        a=2*math.pi*i/7;m.ball('DustCloud'+str(i),.31,(.72*math.cos(a),-.23,.72*math.sin(a)),CREAM)
    star(m,'CrownEmblem',.50,CORAL,.48);add(m)
    m=Model('OBJ_M08');gem(m,CYAN,1.90,1.55);m.ball('WorldHeart',.70,(0,.23,-.75),MINT)
    m.ball('ContinentA',(.27,.20,.11),(-.16,.42,-1.06),CREAM);m.ball('ContinentB',(.23,.31,.1),(.17,.08,-1.06),GOLD)
    m.ring('WorldOrbit',1.15,.085,-.10,PURPLE,16);add(m)
    m=Model('OBJ_M09');m.ball('PocketSun',1.24,c=GOLD,mat='Neon')
    for i in range(12):
        a=radians(i*30);m.wedge('SolarFlare'+str(i),(.27,.56,.25),(.91*math.sin(a),.91*math.cos(a),0),ORANGE,(0,0,-i*30))
    m.face(.10,-.59,.21,.62);add(m)
    m=Model('OBJ_M10');m.ball('GreatCore',1.14,c=MINT,mat='Neon');m.ring('Equator',.82,.115,0,GOLD,12)
    m.ring('Meridian',.85,.09,0,PURPLE,12,plane='xy')
    for i,p in enumerate([(0,1.1,0),(0,-1.1,0),(-1.1,0,0),(1.1,0,0)]):gem(m,[PINK,BLUE,CORAL,CREAM][i],.36,.33,p,'Node'+str(i))
    # Nodes use simple faceted stones; keep the collectible under its 48-part cap.
    m.parts=[p for p in m.parts if not (p['name'].startswith('Node') and ('Base' in p['name'] or 'Glimmer' in p['name']))]
    add(m)

def vacuum_chassis():
    for stage in range(1,8):
        ident='ASP_%02d'%stage;m=Model(ident,category='VacuumBodies')
        color=[(154,137,115),CORAL,MINT,PURPLE,GOLD,BLUE,NAVY][stage-1]
        if stage==1:
            m.cyl('DustyCanister',1.25,1.43,c=color);m.cyl('OldLid',1.40,.20,(0,.82,0),NAVY)
            m.box('DuctTape',(.78,.32,.10),(0,-.10,.63),CREAM,(0,0,-17));m.box('Patch',(.27,.32,.12),(-.34,.45,.61),CORAL,(0,0,13))
            for i,p in enumerate([(-.45,-.32,.53),(.40,.50,.54),(.26,-.52,.56)]):m.ball('Dust'+str(i),(.20,.14,.07),p,BROWN)
        elif stage==2:
            m.box('ToasterBody',(1.55,1.38,1.10),c=color);m.ball('RoundedLid',(1.56,.38,1.13),(0,.69,0),CREAM)
            for x in (-.35,.35):m.box('ToastSlot'+str(x),(.22,.05,.73),(x,.9,0),NAVY)
            m.box('Lever',(.28,.17,.34),(.88,.19,.14),GOLD)
        elif stage==3:
            m.box('IndustrialBody',(1.38,1.62,1.12),c=color);m.box('LowerArmor',(1.52,.36,1.22),(0,-.65,0),NAVY)
            for x in (-.53,.53):m.box('CornerRail'+str(x),(.16,1.50,.16),(x,.02,.62),CREAM)
            for y in (-.32,-.06,.20):m.box('CoolingVent'+str(y),(.49,.10,.10),(-.24,y,.61),NAVY)
        elif stage==4:
            m.cyl('CycloneDrum',1.45,1.43,c=color)
            for i in range(5):m.cyl('SwirlRib'+str(i),1.50,.09,(0,-.52+i*.26,0),MINT)
            m.ball('CycloneTop',(1.33,.72,1.30),(0,.87,0),PINK)
        elif stage==5:
            m.box('TreasureBody',(1.59,1.35,1.16),c=color);m.ball('ChestLid',(1.59,.75,1.16),(0,.68,0),ORANGE)
            for x in (-.50,.50):m.box('ChestStrap'+str(x),(.20,1.56,1.19),(x,.11,0),NAVY)
            m.box('BigLock',(.45,.51,.18),(0,.14,.73),CREAM);m.ball('Keyhole',(.10,.15,.07),(0,.15,.84),NAVY)
        elif stage==6:
            m.cyl('CometCanister',1.23,1.85,c=color);m.ball('CometTop',(1.24,.66,1.22),(0,1.07,0),CREAM)
            for side in (-1,1):m.wedge('RocketFin'+str(side),(.46,.92,.64),(side*.76,-.62,0),CORAL,(0,0,-side*8))
            m.cyl('RocketExhaust',.93,.35,(0,-1.09,0),NAVY)
            m.ball('IdleEngine',(0.65,.22,.65),(0,-1.30,0),GOLD,'Neon')
        else:
            m.box('KingBody',(1.67,1.71,1.18),c=color);m.ball('ShoulderShell',(1.80,.54,1.30),(0,.91,0),MINT)
            for side in (-1,1):
                m.cyl('SideMotor'+str(side),.56,1.25,(side*.94,.07,0),GOLD)
                m.cyl('MotorCap'+str(side),.64,.18,(side*.94,.77,0),CORAL)
            m.box('MouthGrille',(1.12,.55,.14),(0,-.15,.68),CREAM)
            for i in range(5):m.box('GrilleBar'+str(i),(.11,.45,.12),((i-2)*.20,-.15,.77),NAVY)
            crown(m,1.22,.75)
        # Shared mount convention: player back is +Z; visible gauges face +Z.
        m.box('HarnessLeft',(.16,1.31,.18),(-.47,0,-.65),NAVY)
        m.box('HarnessRight',(.16,1.31,.18),(.47,0,-.65),NAVY)
        m.box('CarryHandle',(1.04,.16,.19),(0,1.18 if stage<6 else 1.50,0),NAVY)
        for side in (-1,1):m.box('HandlePost'+str(side),(.16,.28,.19),(side*.44,1.06 if stage<6 else 1.38,0),NAVY)
        gaugeY=.32 if stage!=7 else .49
        m.cyl('GaugeRim',.47,.09,(.27,gaugeY,.65),GOLD,axis='z')
        m.cyl('GaugeFace',.34,.02,(.27,gaugeY,.71),CREAM,axis='z')
        m.box('GaugeNeedle',(.035,.22,.025),(.27,gaugeY,.74),CORAL,(0,0,25))
        m.cyl('HoseConnector',.40,.36,(.64,-.39,.25),NAVY,axis='x')
        add(m)

def modules():
    for number in range(1,13):
        m=Model('MOD_%02d'%number,category='Modules')
        if number<=6:
            m.cyl('Connection',.35,.62,(0,.11,.54),NAVY,axis='z')
            m.cyl('ConnectorRing',.44,.11,(0,.11,.86),GOLD,axis='z')
            if number==1:
                m.box('BroomHead',(1.48,.31,.64),(0,0,-.27),CORAL)
                for i in range(8):m.box('Bristle'+str(i),(.10,.20,.38),((i-3.5)*.17,-.24,-.31),CREAM)
            elif number==2:
                for i,(x,z) in enumerate([(0,.14),(.18,-.12),(.03,-.39),(-.20,-.64)]):m.ball('FlexibleHose'+str(i),(.48,.40,.52),(x,.1,z),MINT)
                m.ball('SnakeHead',(.69,.38,.49),(-.24,.10,-.93),GREEN)
                for x in (-.43,-.11):m.ball('SnakeEye'+str(x),.11,(x,.32,-1.00),GOLD)
                m.box('SnakeMouth',(.44,.12,.055),(-.24,.04,-1.19),NAVY)
            elif number==3:
                m.box('FanNeck',(.55,.29,.47),(0,0,.02),CREAM)
                for i in range(5):m.box('FanBlade'+str(i),(.29,.27,.91),((i-2)*.25,0,-.53),PALETTE[i],(0,-(i-2)*13,0))
                m.box('Intake',(1.43,.13,.13),(0,-.05,-1.0),NAVY)
            elif number==4:
                m.cyl('PrecisionTube',.34,1.28,(0,.10,-.25),BLUE,axis='z')
                m.cyl('FineTip',.19,.46,(0,.10,-1.10),METAL,axis='z')
                m.cyl('TargetCollar',.50,.18,(0,.10,-.58),CORAL,axis='z')
                m.box('Scope',(.24,.18,.41),(0,.40,-.15),CREAM)
            elif number==5:
                m.box('RollerFrame',(1.54,.27,.78),(0,.06,-.41),ORANGE)
                m.cyl('Roller',.48,1.37,(0,-.10,-.57),MINT,axis='x')
                for i in range(6):m.cyl('RollerStripe'+str(i),.50,.08,((i-2.5)*.21,-.10,-.57),CREAM,axis='x')
                for side in (-1,1):m.cyl('Wheel'+str(side),.55,.16,(side*.82,-.05,-.34),NAVY,axis='x')
            else:
                m.box('CometIntake',(1.01,.35,.62),(0,.06,-.57),PURPLE)
                for side in (-1,1):m.wedge('Fin'+str(side),(.50,.43,.74),(side*.59,.06,-.25),PINK,(0,0,-side*15))
                star(m,'CometBadge',.28,GOLD,.46)
                m.box('BlackMouth',(.79,.17,.07),(0,.06,-.92),NAVY)
        else:
            m.cyl('MountSocket',.40,.30,(0,-.94,0),NAVY)
            if number==7:
                m.cyl('RustyTank',1.10,1.50,c=(161,139,109));m.cyl('TankLid',1.23,.18,(0,.84,0),NAVY)
                m.box('ClothPatch',(.59,.39,.08),(0,-.1,.57),CREAM,(0,0,15))
                for i in range(3):m.box('PatchStitch'+str(i),(.08,.11,.04),(-.18+i*.18,-.09,.63),CORAL,(0,0,15))
            elif number==8:
                m.box('CargoTank',(1.43,1.45,1.12),c=ORANGE)
                for y in (-.47,.47):m.box('CargoBand'+str(y),(1.49,.18,1.17),(0,y,0),NAVY)
                m.box('CargoBuckle',(.41,.37,.12),(0,0,.64),GOLD)
                for side in (-1,1):m.box('SideHandle'+str(side),(.19,.51,.50),(side*.82,.26,0),CREAM)
            elif number==9:
                m.ball('LightTank',(1.05,1.53,.97),c=CREAM)
                for side in (-1,1):
                    for i in range(3):m.ball('Feather%d%d'%(side,i),(.65-i*.10,.23,.20),(side*(.57+i*.09),.24-i*.22,.06),CYAN)
                m.cyl('LightCap',.67,.18,(0,.81,0),MINT)
            elif number==10:
                for i in range(6):m.cyl('SpiralTier'+str(i),.55+i*.12,.23,(0,-.63+i*.24,0),MINT if i%2 else PURPLE)
                m.cyl('VortexTop',1.34,.17,(0,.82,0),NAVY)
                m.cyl('VortexEye',.62,.04,(0,.93,0),CYAN,mat='Neon')
            elif number==11:
                m.box('SortingTank',(1.39,1.44,1.0),c=NAVY)
                for i,c in enumerate((CORAL,MINT,GOLD)):
                    m.box('Drawer'+str(i),(1.13,.35,.16),(0,-.43+i*.43,.58),c)
                    m.box('Handle'+str(i),(.47,.07,.11),(0,-.43+i*.43,.72),CREAM)
                m.box('SortingLid',(1.52,.17,1.13),(0,.83,0),CREAM)
            else:
                m.ball('OrbitalTank',(1.2,1.53,1.2),c=BLUE)
                m.ring('OrbitA',.83,.10,0,GOLD,12)
                m.cyl('TopPort',.54,.18,(0,.86,0),CREAM)
                m.ball('EnergyWindow',(.57,.57,.13),(0,.14,.62),CYAN,'Neon')
        add(m)

def decor():
    # Mado: original toy shopkeeper, front -Z. No externally licensed avatar.
    m=Model('DEC_MADO','Mado Boulon','Decor')
    for side in (-1,1):
        m.box('Boot'+str(side),(.54,.30,.77),(side*.34,.17,-.12),NAVY)
        m.box('Leg'+str(side),(.45,.83,.47),(side*.34,.65,.04),BLUE)
    m.ball('Jacket',(1.49,1.29,.90),(0,1.54,0),CORAL)
    m.box('Apron',(.97,1.01,.13),(0,1.38,-.49),CREAM)
    m.box('ApronPocket',(.64,.35,.10),(0,1.27,-.59),MINT)
    m.box('Pencil',(.065,.41,.065),(-.13,1.49,-.67),GOLD,(0,0,-8))
    m.cyl('Neck',.42,.22,(0,2.17,0),(233,176,137))
    m.ball('Head',(1.12,1.19,.99),(0,2.74,-.01),(237,183,143))
    m.ball('Hair',(1.18,.87,1.0),(0,3.02,.17),CREAM)
    m.ball('HairBun',.65,(0,3.08,.65),CREAM)
    m.ball('Nose',(.18,.19,.21),(0,2.69,-.56),(233,158,117))
    for side in (-1,1):
        m.cyl('GlassesRim'+str(side),.40,.07,(side*.27,2.86,-.51),NAVY,axis='z')
        m.cyl('GlassesLens'+str(side),.29,.035,(side*.27,2.86,-.56),CYAN,axis='z')
        m.ball('Eye'+str(side),.08,(side*.27,2.86,-.59),INK)
        m.ball('Cheek'+str(side),(.20,.13,.07),(side*.38,2.55,-.48),CORAL)
    m.box('GlassesBridge',(.17,.055,.045),(0,2.86,-.56),NAVY)
    m.box('MadoSmile',(.30,.055,.04),(0,2.49,-.53),NAVY)
    m.rod('LeftSleeve',(-.61,1.89,0),(-.98,1.40,-.13),.40,CORAL)
    m.ball('LeftHand',.35,(-1.01,1.30,-.16),(237,183,143))
    m.rod('RightSleeve',(.63,1.89,0),(.96,2.16,-.07),.40,CORAL)
    m.ball('RightHand',.35,(1.0,2.32,-.11),(237,183,143))
    m.rod('ShopWrench',(1.0,2.26,-.08),(1.02,2.89,-.08),.12,METAL)
    m.box('WrenchBase',(.41,.12,.15),(1.02,2.96,-.08),METAL)
    for side in (-1,1):m.box('WrenchJaw'+str(side),(.12,.28,.15),(1.02+side*.15,3.10,-.08),METAL)
    add(m)

    m=Model('DEC_GOU','Le chariot à popcorn','Decor');m.box('CartBody',(1.82,.88,1.23),(0,.95,0),CORAL)
    m.box('Counter',(2.02,.17,1.43),(0,1.47,0),CREAM)
    for side in (-1,1):
        m.cyl('CartWheel'+str(side),.72,.16,(side*1.02,.45,0),NAVY,axis='x')
        m.cyl('WheelHub'+str(side),.31,.18,(side*1.12,.45,0),GOLD,axis='x')
        m.cyl('CanopyPost'+str(side),.11,1.43,(side*.8,2.16,.38),MINT)
    m.box('Canopy',(2.16,.20,1.58),(0,2.93,0),MINT)
    for i in range(5):m.box('CanopyStripe'+str(i),(.22,.055,1.60),((i-2)*.43,3.07,0),CREAM)
    for i in range(3):
        m.cyl('PopcornTub'+str(i),.45,.43,((i-1)*.54,1.76,0),GOLD)
        m.ball('PopcornMound'+str(i),(.49,.27,.49),((i-1)*.54,2.0,0),CREAM)
    add(m)

    m=Model('DEC_JOU','Le présentoir des jouets','Decor');m.box('ToyShelf',(2.1,.20,1.16),(0,.18,0),MINT)
    for x in (-.95,.95):m.box('ShelfSide'+str(x),(.18,1.9,1.16),(x,1.02,0),CORAL)
    for y in (1.02,1.90):m.box('ShelfBoard'+str(y),(1.95,.16,1.16),(0,y,0),CREAM)
    for i in range(3):
        m.box('LetterBlock'+str(i),(.51,.51,.51),((i-1)*.58,.58,-.1),PALETTE[i])
        m.cyl('BlockDot'+str(i),.18,.04,((i-1)*.58,.58,-.39),CREAM,axis='z')
    m.ball('TeddyBody',(.59,.59,.42),(-.43,1.37,-.03),ORANGE);m.ball('TeddyHead',.43,(-.43,1.76,-.03),ORANGE)
    for side in (-1,1):m.ball('TeddyEar'+str(side),.19,(-.43+side*.2,1.9,-.03),GOLD)
    m.cyl('ToyRocket',.33,.52,(.42,1.41,0),BLUE);m.ball('ToyRocketNose',(.33,.37,.33),(.42,1.81,0),CORAL);add(m)

    m=Model('DEC_ATE','L’établi des bricoleurs','Decor');m.box('Workbench',(2.25,.20,1.34),(0,1.35,0),ORANGE)
    for x in (-.85,.85):
        for z in (-.44,.44):m.box('BenchLeg'+str(x)+str(z),(.20,1.17,.20),(x,.66,z),NAVY)
    m.box('Pegboard',(2.2,1.19,.12),(0,2.04,.60),MINT)
    for x in (-.70,0,.70):
        for y in (1.75,2.1,2.45):m.ball('Peg'+str(x)+str(y),.07,(x,y,.49),NAVY)
    m.box('HammerHandle',(.10,.53,.11),(-.70,2.1,.41),CREAM,(0,0,-15));m.box('HammerHead',(.49,.20,.22),(-.78,2.41,.41),METAL)
    m.box('Toolbox',(.92,.44,.62),(.39,1.65,-.05),CORAL);m.box('ToolboxHandle',(.43,.13,.14),(.39,1.94,-.05),NAVY)
    m.cyl('PaintCan',.43,.45,(-.64,1.68,-.07),GOLD);add(m)

    m=Model('DEC_SAL','Le salon moelleux','Decor');m.box('SofaBase',(2.18,.50,1.22),(0,.59,0),MINT);m.ball('SofaBack',(2.16,1.03,.51),(0,1.12,.47),MINT)
    for side in (-1,1):m.ball('SofaArm'+str(side),(.50,.61,1.18),(side*1.02,.97,0),CYAN)
    for side in (-1,1):
        m.box('SeatCushion'+str(side),(.85,.26,.89),(side*.46,.93,-.10),CREAM)
        m.box('Pillow'+str(side),(.62,.64,.28),(side*.62,1.43,.12),CORAL if side<0 else GOLD,(0,0,side*12))
    for x in (-.84,.84):
        for z in (-.35,.37):m.cyl('SofaFoot'+str(x)+str(z),.18,.39,(x,.21,z),NAVY)
    add(m)

    m=Model('DEC_TRE','Le coffre des merveilles','Decor');m.box('Chest',(2.1,.94,1.33),(0,.64,0),ORANGE);m.ball('ArchedLid',(2.1,.81,1.34),(0,1.27,0),GOLD)
    for x in (-.72,.72):m.box('ChestBand'+str(x),(.24,1.29,1.39),(x,.81,0),NAVY)
    m.box('LockPlate',(.49,.55,.16),(0,.76,-.75),CREAM);m.ball('Keyhole',(.14,.17,.045),(0,.79,-.85),NAVY)
    for i in range(5):m.cyl('Coin'+str(i),.38,.09,(-.86+i*.37,.20,-1.0+(i%2)*.22),GOLD)
    gem(m,CYAN,.64,.63,(.75,.28,-.84),'ChestGem');add(m)

    m=Model('DEC_COS','Le télescope des miettes','Decor');m.cyl('TelescopeTube',.73,1.95,(0,1.79,0),CREAM,r=(0,58,0))
    m.cyl('Objective',.84,.18,(-.50,1.79,.81),NAVY,r=(0,58,0));m.cyl('BlueLens',.67,.04,(-.57,1.79,.91),CYAN,r=(0,58,0),mat='Glass')
    m.cyl('Eyepiece',.28,.28,(.61,1.79,-.97),NAVY,r=(0,58,0));m.cyl('Mount',.42,.62,(0,1.31,0),MINT)
    for i in range(3):
        a=i*2*math.pi/3;m.rod('Tripod'+str(i),(0,1.01,0),(.83*math.cos(a),.10,.83*math.sin(a)),.16,NAVY)
    m.cyl('FocusKnob',.31,.22,(.25,1.63,.14),CORAL,axis='x');add(m)

    m=Model('DEC_TROPHY','Trophée du Grand Bazar','Decor');m.box('TrophyBase',(1.52,.33,1.04),(0,.18,0),NAVY);m.box('Nameplate',(.84,.17,.06),(0,.19,-.55),CREAM)
    m.cyl('Pedestal',.43,.55,(0,.60,0),GOLD);m.ball('TrophyCup',(1.37,.83,1.12),(0,1.11,0),GOLD);m.cyl('CupLip',1.44,.11,(0,1.51,0),ORANGE)
    for side in (-1,1):
        for i in range(5):
            a=-math.pi/2+i*math.pi/4;m.ball('Handle%d%d'%(side,i),.20,(side*(.67+.42*math.cos(a)),1.18+.42*math.sin(a),0),GOLD)
    star(m,'WinnerStar',1.67,CREAM,.67);add(m)

def main():
    collectibles();vacuum_chassis();modules();decor()
    expected={a['id'] for a in DESIGN['assets'] if a['type'] in ('collectible','vacuum_chassis','nozzle','tank')}
    assert expected.issubset({m['id'] for m in MODELS})
    assert len(MODELS)==87, len(MODELS)
    assert len({m['id'] for m in MODELS})==len(MODELS)
    OUT.mkdir(parents=True,exist_ok=True)
    path=OUT/'models.json'
    path.write_text(json.dumps({'models':MODELS},ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    print('Authored',len(MODELS),'models;',sum(len(m['parts']) for m in MODELS),'parts ->',path)

if __name__=='__main__':main()
