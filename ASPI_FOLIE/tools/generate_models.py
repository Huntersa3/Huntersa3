#!/usr/bin/env python3
"""ASPI FOLIE v3 model authoring: 62 collectibles redesigned in the chunky,
saturated, big-silhouette style of popular Roblox simulators (large primary
mass, few tiny details, faces on the cute ones, high-contrast accents).

Vacuum chassis, modules and decor still come from generate_models_legacy.py.
Run: python tools/generate_models.py  (then tools/stylize_models.py)
"""
import json
import math
from pathlib import Path

import generate_models_legacy as L
from generate_models_legacy import Model, add, MODELS, star, gem, crown, right_triangle, radians

ROOT = L.ROOT
OUT = L.OUT

# Punchy palette.
NAVY=(30,42,80); INK=(24,28,48); WHITE=(255,255,255); CREAM=(255,243,214)
RED=(255,72,84); CORAL=(255,118,96); ORANGE=(255,150,50); GOLD=(255,204,60); YELLOW=(255,230,90)
LIME=(150,235,80); GREEN=(70,205,120); MINT=(60,225,190); CYAN=(80,215,255); BLUE=(60,140,255)
PURPLE=(150,100,255); VIOLET=(200,120,255); PINK=(255,120,190); ROSE=(255,170,210)
BROWN=(160,100,60); TAN=(220,170,110); METAL=(170,185,205); DARKMETAL=(96,110,135); GLASSBLUE=(120,200,255)
PALETTE=[RED,ORANGE,GOLD,GREEN,CYAN,PURPLE,PINK]

def face(m,y=0,z=-.5,spacing=.28,scale=1,happy=True,prefix='F'):
    """Big friendly eyes + smile, the simulator way."""
    for side in (-1,1):
        m.ball(prefix+'EyeWhite'+str(side),(.30*scale,.34*scale,.14*scale),(side*spacing,y,z),WHITE)
        m.ball(prefix+'Eye'+str(side),(.16*scale,.20*scale,.10*scale),(side*spacing+.02*scale,y+.02*scale,z-.06*scale),INK)
        m.ball(prefix+'Shine'+str(side),(.06*scale,.07*scale,.05*scale),(side*spacing-.03*scale,y+.08*scale,z-.11*scale),WHITE)
    if happy:
        m.ball(prefix+'Smile',(.34*scale,.12*scale,.08*scale),(0,y-.22*scale,z-.02*scale),INK)
    for side in (-1,1):
        m.ball(prefix+'Cheek'+str(side),(.14*scale,.09*scale,.05*scale),(side*(spacing+.18*scale),y-.14*scale,z-.02*scale),ROSE)
    return m

def rounded_box(m,n,size,p=(0,0,0),c=MINT,r=(0,0,0),mat='SmoothPlastic'):
    """Box with ball-capped edges for a soft toy silhouette."""
    m.box(n,size,p,c,r,mat)
    w,h,d=size
    rad=min(w,h,d)*.5
    for sx in (-1,1):
        m.ball(n+'Cap'+str(sx),(rad*2*.98,h*.98,d*.98),(p[0]+sx*(w/2-rad*.1),p[1],p[2]),c,mat)
    return m

def torus(m,n,radius,thickness,y=0,c=GOLD,count=14,center=(0,0,0),plane='xz',mat='SmoothPlastic'):
    for i in range(count):
        t=2*math.pi*i/count
        if plane=='xz':p=(center[0]+radius*math.cos(t),center[1]+y,center[2]+radius*math.sin(t))
        elif plane=='xy':p=(center[0]+radius*math.cos(t),center[1]+y+radius*math.sin(t),center[2])
        else:p=(center[0],center[1]+y+radius*math.cos(t),center[2]+radius*math.sin(t))
        m.ball(n+str(i+1),thickness*2,p,c,mat)
    return m

def sprinkles(m,prefix,points,colors=PALETTE):
    for i,(x,y,z,a) in enumerate(points):
        m.box(prefix+str(i),(.30,.11,.11),(x,y,z),colors[i%len(colors)],(0,a,0))
    return m

def bolt(m,prefix,p,diam=.5,length=1.0,c=METAL,axis='y'):
    m.cyl(prefix+'Shaft',diam,length,p,c,axis=axis,mat='Metal')
    return m

def hexnut(m,prefix,center,size=1.0,thick=.55,c=METAL,mat='Metal'):
    for i in range(6):
        t=radians(i*60)
        m.box(prefix+'Side'+str(i),(.62*size,thick,.36*size),(center[0]+.50*size*math.cos(t),center[1],center[2]+.50*size*math.sin(t)),c,(0,-i*60+90,0),mat)
    m.cyl(prefix+'Core',.9*size,thick*.98,center,c,mat=mat)
    return m

def duck(m,body=GOLD,beak=ORANGE,wing=None,crown_on=False,astral=False):
    wing=wing or ORANGE
    m.ball('Body',(1.7,1.25,1.7),(0,.1,.1),body)
    m.ball('Chest',(1.3,1.0,1.0),(0,.05,-.45),body)
    m.ball('Head',1.15,(0,.95,-.45),body)
    m.ball('Beak',(.78,.30,.62),(0,.82,-1.05),beak)
    m.ball('BeakLow',(.6,.18,.5),(0,.70,-1.0),(230,120,40) if not astral else PINK)
    for s in (-1,1):
        m.ball('Wing'+str(s),(.36,.72,.95),(s*.78,.2,.15),wing)
    m.wedge('Tail',(.6,.5,.6),(0,.55,.85),body,(0,180,0))
    face(m,1.05,-.95,.28,.9)
    if crown_on:crown(m,1.55,.85)
    if astral:
        torus(m,'Halo',1.3,.10,.0,CYAN,14,mat='Neon')
        star(m,'HaloStar',1.95,CREAM,.45)
        for i in range(6):
            t=radians(i*60);m.ball('Sparkle'+str(i),.13,(1.55*math.cos(t),.5+.4*math.sin(t*2),1.55*math.sin(t)),YELLOW,'Neon')
    return m

def robot(m,body=MINT,head=CREAM,disco=False):
    m.ball('Base',(1.7,1.3,1.5),(0,-.15,0),body)
    rounded_box(m,'Head',(1.35,.95,.95),(0,.85,-.05),head)
    m.box('Visor',(1.1,.42,.14),(0,.9,-.55),NAVY)
    for s in (-1,1):
        m.ball('EyeLight'+str(s),.2,(s*.3,.92,-.64),CYAN if not disco else PINK,'Neon')
        m.ball('Arm'+str(s),(.4,.8,.4),(s*1.0,.05,0),CORAL if not disco else GOLD)
    m.cyl('Antenna',.12,.4,(0,1.5,0),METAL)
    m.ball('AntennaTip',.3,(0,1.78,0),RED if not disco else PINK,'Neon')
    m.cyl('Belly',.45,.1,(0,-.05,-.72),GOLD,axis='z')
    if disco:
        for row in range(2):
            for col in range(4):m.box('Tile%d%d'%(row,col),(.2,.18,.06),((col-1.5)*.26,.5+row*.26,-.57),PALETTE[(row+col)%7],mat='Neon')
        for s in (-1,1):m.box('Boot'+str(s),(.5,.28,.6),(s*.45,-.7,-.1),WHITE)
        torus(m,'DiscoRing',1.15,.08,-.45,GOLD,12,mat='Neon')
    return m

def battery(m,c=BLUE,thunder=False):
    m.cyl('Cell',1.2,1.6,(0,0,0),c)
    for y in (-.82,.82):m.cyl('Cap'+str(y),1.26,.16,(0,y,0),GOLD if thunder else METAL,mat='Metal')
    m.cyl('Contact',.5,.22,(0,.98,0),GOLD,mat='Metal')
    m.box('Label',(.7,.85,.12),(0,0,-.57),CREAM)
    m.box('PlusV',(.12,.42,.06),(0,.15,-.65),RED)
    m.box('PlusH',(.42,.12,.06),(0,.15,-.65),RED)
    if thunder:
        for i,(x,y,a) in enumerate([(-.1,.45,-22),(.08,.1,22),(-.04,-.28,-22)]):m.box('Bolt'+str(i),(.24,.46,.14),(x,y,-.75),YELLOW,(0,0,a),'Neon')
        for s in (-1,1):m.cyl('Electrode'+str(s),.22,1.2,(s*.78,0,0),METAL,mat='Metal')
        torus(m,'Arc',1.05,.07,.0,CYAN,12,plane='xy',mat='Neon')
    return m

def cloud(m,prefix='Cloud',c=WHITE,offset=(0,0,0),scale=1):
    pts=[(-.65,0,0,1.0),(0,.28,0,1.3),(.65,.02,0,1.0),(-.32,-.2,.05,1.0),(.34,-.2,.05,.95),(0,-.25,-.35,1.0)]
    for i,(x,y,z,s) in enumerate(pts):m.ball(prefix+str(i),(s*scale,s*.72*scale,.9*scale),(offset[0]+x*scale,offset[1]+y*scale,offset[2]+z*scale),c)
    return m

def heart(m,prefix='Heart',c=RED,center=(0,.1,0),scale=1,mat='SmoothPlastic'):
    x,y,z=center
    m.ball(prefix+'L',(.95*scale,.95*scale,.62*scale),(x-.36*scale,y+.25*scale,z),c,mat)
    m.ball(prefix+'R',(.95*scale,.95*scale,.62*scale),(x+.36*scale,y+.25*scale,z),c,mat)
    m.box(prefix+'P',(.9*scale,.9*scale,.6*scale),(x,y-.15*scale,z),c,(0,0,45),mat)
    return m

def rocket(m):
    m.cyl('Body',.95,1.5,(0,.2,0),WHITE)
    m.ball('Nose',(.95,.95,.95),(0,1.15,0),RED)
    m.cyl('Band',.98,.22,(0,.55,0),RED)
    m.cyl('Engine',.7,.32,(0,-.7,0),DARKMETAL,mat='Metal')
    m.cyl('PortRim',.55,.14,(0,.25,-.45),GOLD,axis='z')
    m.ball('Port',(.4,.4,.16),(0,.25,-.55),CYAN,'Glass',.1)
    for i in range(3):
        t=radians(i*120)
        m.wedge('Fin'+str(i),(.3,.85,.7),(.55*math.sin(t),-.35,.55*math.cos(t)),BLUE,(0,i*120,0))
    m.ball('Flame',(.55,.8,.55),(0,-1.2,0),ORANGE,'Neon')
    m.ball('FlameCore',(.3,.5,.3),(0,-1.3,0),YELLOW,'Neon')
    return m

def dino(m,body=GREEN,prism=False):
    m.ball('Body',(1.4,1.2,1.8),(0,.25,.15),body)
    m.ball('Head',(1.1,1.0,1.05),(0,.95,-.6),body)
    m.ball('Snout',(.85,.45,.75),(0,.72,-1.1),CREAM if not prism else PINK)
    face(m,1.05,-1.05,.3,.85)
    for s in (-1,1):
        m.ball('Foot'+str(s),(.5,.38,.7),(s*.5,-.4,-.25),GOLD if not prism else CORAL)
        m.ball('Arm'+str(s),(.34,.4,.5),(s*.72,.3,-.45),body)
    m.wedge('Tail',(.5,.8,1.3),(0,.3,1.25),body,(0,180,0))
    for i in range(4):m.wedge('Spine'+str(i),(.3,.5,.4),(0,.95-i*.1,-.05+i*.42),PALETTE[i] if prism else YELLOW)
    if prism:
        for s in (-1,1):m.wedge('Horn'+str(s),(.26,.5,.22),(s*.35,1.6,-.6),VIOLET)
        gem(m,PINK,.36,.36,(0,.66,-1.36),'NoseGem')
        torus(m,'PrismRing',1.3,.08,-.2,CYAN,12,mat='Neon')
    else:
        for s in (-1,1):
            m.wedge('Wing'+str(s),(.7,.85,.35),(s*.9,.7,.2),RED,(0,0,-s*28))
            for z in (-.4,.65):m.cyl('Wheel'+str(s)+str(z),.55,.24,(s*.75,-.5,z),NAVY,axis='x')
    return m

def cookie(m,prefix='Cookie',c=TAN,center=(0,0,0),diam=1.8,chips=6,facey=True):
    x,y,z=center
    m.cyl(prefix,diam,.5,center,c)
    m.cyl(prefix+'Top',diam*.92,.14,(x,y+.3,z),(235,185,120))
    for i in range(chips):
        t=radians(i*360/chips+20);r=diam*.33
        m.ball(prefix+'Chip'+str(i),(.32,.2,.32),(x+r*math.cos(t),y+.36,z+r*math.sin(t)),(70,40,30))
    if facey:face(m,y+.05,z-diam/2*.93,.26,.7)
    return m

def spool(m):
    m.cyl('Core',1.0,1.4,(0,0,0),PINK)
    for y in (-.75,.75):m.cyl('Flange'+str(y),1.5,.2,(0,y,0),CREAM)
    for i in range(5):m.cyl('Thread'+str(i),1.06,.16,(0,-.55+i*.27,0),ROSE if i%2 else PINK)
    m.rod('Needle',(-.9,.9,-.2),(.9,.2,.5),.12,METAL,'Metal')
    m.ball('NeedleEye',.18,(-.9,.9,-.2),GOLD)
    return m

def sock(m):
    torus(m,'Roll',.55,.42,0,RED,12,plane='xy')
    m.ball('Center',(.75,.75,.9),(0,0,0),CREAM)
    for i in range(3):m.box('Stripe'+str(i),(1.5,.14,1.0),(0,-.35+i*.35,0),WHITE)
    face(m,.1,-.55,.22,.7)
    return m

def coin(m,c=GOLD,star_on=True,diam=1.6):
    m.cyl('Coin',diam,.32,(0,0,0),c,axis='z',mat='Metal')
    m.cyl('Rim',diam*1.06,.2,(0,0,0),(230,160,40),axis='z',mat='Metal')
    if star_on:
        m.cyl('Disc',diam*.8,.36,(0,0,0),(250,225,120),axis='z')
        star(m,'Star',-.19,c,diam*.33)
        for p in m.parts[-11:]:
            if p['name'].startswith('Star'):
                p['rotation']=[90,0,0];p['position']=[p['position'][0],p['position'][2],-.2] if p['name']=='StarCenter' else [p['position'][0],p['position'][2],-.2]
    return m

def pebble(m):
    m.ball('Stone',(1.7,1.2,1.5),(0,0,0),(150,160,180))
    for i,(x,y,z,s) in enumerate([(-.5,.3,-.5,.4),(.45,.45,-.3,.32),(.1,.5,.45,.36),(-.2,-.2,-.75,.3)]):m.ball('Crater'+str(i),(s,s*.5,s),(x,y,z),(110,120,145))
    m.box('Glow',(.9,.12,.12),(0,.1,-.7),CYAN,(0,0,25),'Neon')
    m.box('Glow2',(.6,.12,.12),(.35,-.2,-.72),CYAN,(0,0,-40),'Neon')
    return m

def macaron(m):
    for y,s in ((.35,1),(-.35,1)):m.ball('Shell'+str(y),(1.9,.75,1.9),(0,y,0),PINK)
    m.cyl('Cream',1.7,.35,(0,0,0),CREAM)
    for i in range(8):
        t=radians(i*45);m.ball('Bump'+str(i),.28,(.85*math.cos(t),.05,.85*math.sin(t)),ROSE)
    face(m,.35,-.85,.28,.8)
    return m

def spoon(m,c=METAL,gold=False):
    m.ball('Bowl',(1.0,.26,1.2),(0,.1,-.6),c,'Metal')
    m.ball('Inset',(.74,.1,.86),(0,.22,-.62),CREAM if gold else NAVY)
    m.box('Handle',(.26,.2,1.15),(.02,.2,.4),c,(-8,0,-9),'Metal')
    m.ball('HandleEnd',(.42,.24,.46),(.1,.32,1.0),c,'Metal')
    if gold:
        gem(m,PURPLE,.45,.45,(.1,.45,.95),'RoyalGem')
        for i in range(3):m.ball('Pearl'+str(i),.16,(0,.33,.05+i*.25),WHITE)
        torus(m,'Sparkle',1.2,.06,.2,YELLOW,10,mat='Neon')
    return m

def die(m):
    rounded_box(m,'Cube',(1.5,1.5,1.5),(0,0,0),RED)
    pips={'front':[(0,0)],'top':[(-.4,-.4),(.4,.4)],'right':[(-.4,-.4),(0,0),(.4,.4)]}
    for (x,y) in pips['front']:m.ball('Pf%d%d'%(x*10,y*10),(.3,.3,.1),(x,y,-.76),WHITE)
    for (x,z) in pips['top']:m.ball('Pt%d%d'%(x*10,z*10),(.3,.1,.3),(x,.76,z),WHITE)
    for (y,z) in pips['right']:m.ball('Pr%d%d'%(y*10,z*10),(.1,.3,.3),(.76,y,z),WHITE)
    return m

def wrench(m,c=METAL,gold=False):
    m.box('Handle',(.45,.3,1.9),(0,0,.3),c,(0,0,0),'Metal')
    m.cyl('Head',1.1,.34,(0,0,-.9),c,mat='Metal')
    m.box('Jaw',(.5,.4,.5),(0,0,-1.25),(60,70,90) if not gold else GOLD)
    for i in range(6):m.cyl('Spring'+str(i),.6,.1,(0,.05,.5+i*.18),GOLD if not gold else CYAN,mat='Metal')
    m.ball('Knob',.5,(0,0,1.4),RED if not gold else PINK)
    if gold:
        for i in range(3):m.ball('Pearl'+str(i),.2,(0,.35,-.2+i*.3),WHITE)
        gem(m,CYAN,.4,.4,(0,.3,-.9),'KeyGem')
    return m

def magnet(m):
    for i in range(7):
        t=math.pi*i/6
        m.ball('Arc'+str(i),(.6,.6,.62),(.7*math.cos(t),.4+.7*math.sin(t),0),RED)
    for s in (-1,1):
        m.box('Leg'+str(s),(.58,.9,.6),(s*.7,-.15,0),RED)
        m.box('Tip'+str(s),(.6,.4,.62),(s*.7,-.75,0),METAL,mat='Metal')
        m.box('Zap'+str(s),(.22,.5,.12),(s*.7,-1.15,0),CYAN,(0,0,s*20),'Neon')
    return m

def pearl(m):
    m.ball('ShellBottom',(1.9,.5,1.7),(0,-.3,0),ROSE)
    m.ball('ShellTop',(1.9,.5,1.7),(0,.55,.6),PINK)
    for i in range(6):m.wedge('Ridge'+str(i),(.25,.3,.9),(-.7+i*.28,.68,.75),ROSE,(0,0,0))
    m.ball('Pearl',1.1,(0,.2,-.15),(245,240,255),'SmoothPlastic')
    m.ball('PearlShine',(.3,.3,.15),(-.25,.55,-.6),WHITE)
    return m

def cherry(m):
    for s in (-1,1):
        m.ball('Cherry'+str(s),1.15,(s*.55,-.1,0),RED,'Glass',.05)
        m.ball('CherryCore'+str(s),.8,(s*.55,-.1,0),(200,30,60))
        m.ball('Shine'+str(s),(.3,.3,.15),(s*.55-.2,.25,-.45),WHITE)
        m.rod('Stem'+str(s),(s*.55,.4,0),(0,1.2,0),.12,GREEN)
    m.ball('Leaf',(.9,.2,.5),(.3,1.25,0),LIME)
    return m

def donut(m):
    torus(m,'Dough',.85,.42,0,(240,170,90),14)
    torus(m,'Icing',.85,.34,.16,PINK,14)
    sprinkles(m,'Sprinkle',[(.7,.5,.3,30),(-.6,.5,.5,70),(0,.5,-.85,10),(.85,.5,-.35,110),(-.85,.5,-.2,50),(.3,.5,.8,150),(-.35,.5,-.75,20)])
    face(m,.35,-.85,.24,.7)
    return m

def marble(m):
    m.ball('Marble',1.7,(0,0,0),(70,50,150),'Glass',.05)
    m.ball('Core',1.4,(0,0,0),(60,40,130))
    m.ball('Swirl1',(1.5,.5,1.5),(0,.15,0),PURPLE)
    m.ball('Swirl2',(1.4,.35,1.4),(0,-.25,0),PINK)
    for i in range(5):
        t=radians(i*72);m.ball('Star'+str(i),.16,(.75*math.cos(t),.55*math.sin(t*1.7),.75*math.sin(t)),YELLOW,'Neon')
    m.ball('Shine',(.4,.4,.2),(-.4,.55,-.6),WHITE)
    return m

def gear(m,c=GOLD,sunface=True,teeth=8,diam=1.6):
    m.cyl('Disc',diam,.5,(0,0,0),c,axis='z',mat='Metal')
    for i in range(teeth):
        t=radians(i*360/teeth)
        m.box('Tooth'+str(i),(.45,.42,.5),(diam/2*math.cos(t),diam/2*math.sin(t),0),c,(0,0,i*360/teeth),'Metal')
    m.cyl('Hub',.5,.6,(0,0,0),DARKMETAL,axis='z',mat='Metal')
    if sunface:
        m.cyl('SunFace',diam*.75,.14,(0,0,-.3),YELLOW,axis='z')
        face(m,.05,-.4,.25,.75)
    return m

def bulb(m):
    m.ball('Glass',(1.5,1.6,1.5),(0,.35,0),PINK,'Neon')
    m.ball('GlassShine',(.35,.45,.2),(-.4,.7,-.6),WHITE)
    m.cyl('Neck',.8,.4,(0,-.5,0),METAL,mat='Metal')
    for i in range(3):m.cyl('Screw'+str(i),.72,.12,(0,-.7-i*.16,0),DARKMETAL,mat='Metal')
    m.ball('Tip',.3,(0,-1.25,0),NAVY)
    sprinkles(m,'Candy',[(.5,.4,-.55,20),(-.5,.2,-.55,-30),(.1,.85,-.45,60)],[WHITE,CYAN,YELLOW])
    return m

def remote(m):
    rounded_box(m,'Body',(1.1,.35,2.1),(0,0,0),NAVY)
    m.ball('Pad',(.7,.2,.7),(0,.2,.45),METAL)
    for i,(x,z,c) in enumerate([(-.3,-.2,RED),(.3,-.2,GREEN),(-.3,-.6,YELLOW),(.3,-.6,BLUE)]):m.cyl('Btn'+str(i),.32,.2,(x,.25,z),c)
    m.box('Screen',(.7,.12,.35),(0,.22,.9),CYAN,mat='Neon')
    m.cyl('Antenna',.1,.9,(0,.2,-1.45),METAL,axis='z',mat='Metal')
    m.ball('AntennaTip',.22,(0,.2,-1.9),RED,'Neon')
    return m

def comet(m):
    gem(m,CYAN,1.2,1.1,(-.5,.2,0),'Head')
    for i in range(5):m.ball('Tail'+str(i),.7-i*.11,(.2+i*.4,.25+i*.12,0),[CYAN,BLUE,PURPLE,PINK,ROSE][i],'Neon')
    m.ball('Glow',1.5,(-.5,.2,0),CYAN,'Neon',.75)
    return m

def starmap(m):
    m.box('Paper',(2.0,.08,1.4),(0,0,0),(255,240,200))
    for s in (-1,1):m.cyl('Roll'+str(s),.32,1.5,(s*1.05,.08,0),TAN,axis='z')
    for i,(x,z) in enumerate([(-.6,-.4),(-.1,.3),(.4,-.3),(.7,.4),(.2,.5)]):m.ball('Star'+str(i),.16,(x,.1,z),YELLOW,'Neon')
    m.rod('Line1',(-.6,.09,-.4),(-.1,.09,.3),.05,CYAN,'Neon');m.rod('Line2',(-.1,.09,.3),(.4,.09,-.3),.05,CYAN,'Neon');m.rod('Line3',(.4,.09,-.3),(.7,.09,.4),.05,CYAN,'Neon')
    return m

def waffle(m):
    m.box('Waffle',(1.8,.45,1.8),(0,0,0),(235,170,80))
    for x in (-.55,0,.55):
        for z in (-.55,0,.55):m.box('Dimple%d%d'%(x*10,z*10),(.4,.1,.4),(x,.24,z),(200,130,60))
    m.ball('Butter',(.5,.25,.5),(0,.33,0),YELLOW)
    m.ball('Syrup',(1.0,.12,.8),(.25,.3,-.3),(180,90,40))
    crown(m,.75,.7)
    return m

def cone(m):
    m.wedge('ConeA',(1.0,1.6,.5),(0,-.5,-.25),TAN,(0,0,0))
    m.wedge('ConeB',(1.0,1.6,.5),(0,-.5,.25),TAN,(0,180,0))
    m.cyl('ConeCore',.9,1.5,(0,-.5,0),TAN)
    m.ball('Scoop',1.35,(0,.55,0),(255,90,60))
    m.ball('Scoop2',1.0,(0,1.3,0),ORANGE)
    m.ball('Lava',(.7,.5,.7),(0,1.7,0),YELLOW,'Neon')
    for i,(x,z) in enumerate([(-.5,-.4),(.5,.3),(0,-.6)]):m.ball('Drip'+str(i),(.25,.4,.25),(x,.05,z),ORANGE,'Neon')
    return m

def frame_cube(m):
    pts=[(x,y,z) for x in (-.7,.7) for y in (-.7,.7) for z in (-.7,.7)]
    n=0
    for a in pts:
        for b in pts:
            if a<b and sum(1 for i in range(3) if a[i]!=b[i])==1:
                n+=1;m.rod('Edge'+str(n),a,b,.24,[CYAN,PURPLE,PINK][n%3],'Neon')
    for i,p in enumerate(pts):m.ball('Corner'+str(i),.36,p,NAVY)
    m.ball('Core',.6,(0,0,0),WHITE,'Neon')
    return m

def mech_heart(m):
    heart(m,'Heart',RED,(0,.1,0),1.05)
    gear(m,GOLD,False,6,.7)
    m.parts[-8:]  # gear parts already placed at origin
    for p in m.parts[-8:]:p['position']=[p['position'][0],p['position'][1]+.1,-.45]
    for s in (-1,1):m.cyl('Pipe'+str(s),.22,.9,(s*.75,.9,0),METAL,r=(0,0,s*35),mat='Metal')
    return m

def mushroom_lamp(m):
    m.cyl('Stem',.7,1.3,(0,-.3,0),CREAM)
    m.ball('Cap',(1.9,1.0,1.9),(0,.6,0),RED,'Neon')
    for i,(x,z) in enumerate([(-.5,-.4),(.5,.2),(0,.6),(-.2,-.75)]):m.ball('Dot'+str(i),(.35,.12,.35),(x,1.05,z),WHITE)
    m.cyl('Base',1.1,.25,(0,-1.0,0),NAVY)
    face(m,-.25,-.35,.2,.7)
    return m

def planet(m,mythic=False):
    m.ball('Planet',1.5,(0,0,0),PURPLE)
    m.ball('Land1',(.95,.28,.75),(-.3,.65,-.2),MINT)
    m.ball('Land2',(.5,.4,.75),(.6,-.15,-.15),PINK)
    m.ball('Land3',(.6,.3,.5),(-.4,-.55,.3),CYAN)
    torus(m,'Ring',1.2,.13,-.05,GOLD,16)
    if mythic:
        torus(m,'Ring2',1.45,.09,.15,CYAN,16,mat='Neon')
    return m

def compass(m):
    m.cyl('Case',1.8,.4,(0,0,0),GOLD,mat='Metal')
    m.cyl('Dial',1.55,.12,(0,.24,0),NAVY)
    for i in range(4):
        t=radians(i*90);m.box('Mark'+str(i),(.12,.06,.3),(.6*math.sin(t),.32,.6*math.cos(t)),WHITE,(0,i*90,0))
    m.box('NeedleN',(.14,.08,.7),(0,.34,-.3),RED,(0,0,0),'Neon')
    m.box('NeedleS',(.14,.08,.7),(0,.34,.3),CYAN,(0,0,0),'Neon')
    m.ball('Pivot',.22,(0,.36,0),GOLD)
    m.ball('Star',.3,(0,.3,-.6),YELLOW,'Neon')
    return m

def key(m):
    m.cyl('Bow',1.1,.35,(0,.8,0),GOLD,axis='z',mat='Metal')
    m.cyl('BowHole',.45,.4,(0,.8,0),NAVY,axis='z')
    m.box('Shaft',(.35,1.9,.35),(0,-.4,0),GOLD,(0,0,0),'Metal')
    for i in range(3):m.box('Bit'+str(i),(.5,.32,.32),(.3,-1.2+i*.35,0),GOLD,(0,0,0),'Metal')
    gem(m,CYAN,.5,.5,(0,.8,-.25),'KeyGem')
    torus(m,'Glow',1.0,.06,.8,YELLOW,10,plane='xy',mat='Neon')
    return m

def engine(m):
    m.box('Block',(1.6,1.0,1.2),(0,0,0),GOLD,(0,0,0),'Metal')
    for i in range(3):m.cyl('Piston'+str(i),.4,.6,(-.5+i*.5,.75,0),METAL,mat='Metal')
    m.cyl('Turbine',1.0,.4,(0,.1,-.8),DARKMETAL,axis='z',mat='Metal')
    for i in range(6):
        t=radians(i*60);m.box('Blade'+str(i),(.14,.5,.12),(.28*math.cos(t),.1+.28*math.sin(t),-.95),CYAN,(0,0,i*60),'Neon')
    for s in (-1,1):m.cyl('Pipe'+str(s),.3,.9,(s*.9,-.1,.2),METAL,axis='x',mat='Metal')
    m.ball('Exhaust',(.5,.5,.5),(0,.2,.85),ORANGE,'Neon')
    return m

def cloud_chair(m):
    cloud(m,'Seat',WHITE,(0,-.3,0),1.1)
    cloud(m,'Back',(230,240,255),(0,.55,.6),.85)
    for s in (-1,1):m.ball('Arm'+str(s),(.6,.55,1.1),(s*.95,.05,0),(230,240,255))
    m.box('Cushion',(1.2,.2,1.0),(0,-.05,-.1),PINK)
    torus(m,'Sparkle',1.35,.07,.9,GOLD,10,mat='Neon')
    return m

def sun_gem(m):
    gem(m,GOLD,1.5,1.4,(0,.2,0),'Sun')
    for i in range(8):
        t=radians(i*45);m.box('Ray'+str(i),(.22,.7,.16),(1.1*math.cos(t),.2+1.1*math.sin(t),0),YELLOW,(0,0,i*45+90),'Neon')
    return m

def satellite(m):
    m.box('Bus',(1.0,1.0,1.0),(0,0,0),METAL,(0,0,0),'Metal')
    for s in (-1,1):
        m.box('Panel'+str(s),(1.6,.1,.9),(s*1.45,0,0),BLUE)
        for i in range(3):m.box('Cell%d%d'%(s,i),(.45,.04,.8),(s*(.95+i*.5),.07,0),CYAN,(0,0,0),'Neon')
    m.cyl('Dish',.8,.15,(0,.7,-.2),WHITE,r=(30,0,0))
    m.cyl('Mast',.1,.6,(0,.6,0),METAL)
    m.ball('Light',.25,(0,.95,0),RED,'Neon')
    m.cyl('Thruster',.4,.3,(0,-.65,0),DARKMETAL)
    return m

def aurora(m):
    for i,(x,z,h,c) in enumerate([(0,0,1.9,PURPLE),(-.55,.2,1.3,CYAN),(.5,-.15,1.5,PINK),(.15,.55,1.0,MINT),(-.3,-.5,1.1,VIOLET)]):
        gem(m,c,h,.7,(x,h/2-.4,z),'Crystal'+str(i))
    m.cyl('Rock',1.8,.4,(0,-.55,0),NAVY)
    m.ball('Glow',1.4,(0,.2,0),PURPLE,'Neon',.8)
    return m

def cake(m):
    for i,(d,y,c) in enumerate([(2.0,-.4,PINK),(1.5,.2,CYAN),(1.0,.75,YELLOW)]):
        m.cyl('Tier'+str(i),d,.6,(0,y,0),c)
        m.cyl('Icing'+str(i),d*1.02,.12,(0,y+.3,0),WHITE)
    m.cyl('Candle',.16,.5,(0,1.3,0),RED)
    m.ball('Flame',(.25,.4,.25),(0,1.65,0),ORANGE,'Neon')
    for i in range(6):
        t=radians(i*60);m.ball('Float'+str(i),.15,(1.3*math.cos(t),-.9+.2*math.sin(t*3),1.3*math.sin(t)),YELLOW,'Neon')
    face(m,-.35,-1.0,.28,.75)
    return m

def core(m):
    m.ball('Core',1.3,(0,0,0),PURPLE,'Neon')
    m.ball('Inner',.7,(0,0,0),WHITE,'Neon')
    for i,(r,plane) in enumerate([(1.0,'xz'),(1.0,'xy'),(1.0,'yz')]):torus(m,'Arc'+str(i),r,.11,0,GOLD,14,plane=plane,mat='Metal')
    return m

def bust(m):
    """Original golden caricature bust: long neck, big nose, two gold teeth."""
    G=(255,205,70);GD=(220,160,40)
    m.box('Plinth',(1.6,.3,1.0),(0,-1.3,0),NAVY)
    m.box('Shoulders',(1.5,.6,.8),(0,-.9,0),G,(0,0,0),'Metal')
    m.cyl('Collar',.55,.25,(0,-.55,0),GD,mat='Metal')
    m.cyl('Neck',.42,1.0,(0,-.05,0),G,mat='Metal')
    m.ball('Head',(.95,1.35,.95),(0,.85,0),G,'Metal')
    m.ball('Nose',(.4,.35,.75),(0,.8,-.6),G,'Metal')
    m.ball('NoseTip',.42,(0,.78,-.9),G,'Metal')
    for s in (-1,1):
        m.ball('Ear'+str(s),(.14,.4,.3),(s*.5,.85,0),G,'Metal')
        m.ball('Eye'+str(s),(.22,.26,.14),(s*.22,1.05,-.42),WHITE)
        m.ball('Pupil'+str(s),(.1,.12,.08),(s*.22,1.05,-.49),INK)
        m.box('Tooth'+str(s),(.14,.22,.1),(s*.1,.42,-.6),(255,230,120),(0,0,0),'Neon')
    m.box('Mouth',(.5,.1,.12),(0,.55,-.58),(150,100,30))
    for i in range(3):m.box('Hair'+str(i),(.06,.3,.06),(-.1+i*.1,1.6,.05),GD,(0,0,-15+i*15))
    return m

def plush(m):
    """Original mythic plush: round pastel body, round ears, big shiny eyes, shy smile."""
    B=(200,215,255);B2=(255,205,235);B3=(215,255,235)
    m.ball('Body',(1.5,1.35,1.3),(0,-.25,0),B)
    m.ball('Belly',(.95,.85,.5),(0,-.3,-.5),(255,250,255))
    m.ball('Head',(1.45,1.3,1.35),(0,.85,0),B2)
    for s in (-1,1):
        m.ball('Ear'+str(s),.58,(s*.62,1.5,0),B3)
        m.ball('EarIn'+str(s),.34,(s*.62,1.5,-.2),PINK)
        m.ball('Arm'+str(s),(.42,.6,.42),(s*.8,-.2,-.15),B)
        m.ball('Foot'+str(s),(.5,.35,.55),(s*.4,-.95,-.25),B2)
    face(m,.95,-.62,.3,1.05)
    m.ball('Tuft',(.3,.45,.3),(0,1.55,-.1),YELLOW,'Neon')
    torus(m,'Sparkle',1.35,.07,1.0,YELLOW,10,mat='Neon')
    return m

def brick(m):
    rounded_box(m,'Brick',(2.0,.9,1.0),(0,0,0),RED)
    for x in (-.7,-.23,.23,.7):
        for z in (-.25,.25):m.cyl('Stud%d%d'%(x*100,z*100),.36,.28,(x,.55,z),(255,110,120))
    return m

def foam_star(m):
    star(m,'Star',0,CORAL,1.05)
    for p in m.parts:
        if p['shape']=='cylinder' or p['name'].startswith('StarPoint'):p['size']=[p['size'][0]*1.7 if p['shape']=='cylinder' else p['size'][0],p['size'][1],p['size'][2]] if p['shape']=='cylinder' else p['size']
    face(m,.25,-.25,.22,.7)
    return m

def crystal_star(m):
    star(m,'Star',0,(235,170,90),1.1)
    for i in range(5):
        t=radians(i*72+36);m.ball('Sugar'+str(i),.2,(.5*math.sin(t),.2,.5*math.cos(t)),WHITE)
    gem(m,PINK,.5,.5,(0,.45,0),'CenterGem')
    torus(m,'Glow',1.2,.06,0,YELLOW,12,mat='Neon')
    return m

def infinity_nut(m):
    hexnut(m,'Nut',(0,0,0),1.2,.6,METAL)
    torus(m,'Loop1',.45,.09,.42,CYAN,10,center=(-.42,0,0),plane='xz',mat='Neon')
    torus(m,'Loop2',.45,.09,.42,PINK,10,center=(.42,0,0),plane='xz',mat='Neon')
    return m

def jewel_crown(m):
    m.cyl('Band',1.6,.5,(0,0,0),GOLD,mat='Metal')
    for i in range(6):
        t=radians(i*60);x,z=.72*math.cos(t),.72*math.sin(t)
        m.box('Point'+str(i),(.3,.7,.3),(x,.55,z),GOLD,(0,-i*60,0),'Metal')
        m.ball('Jewel'+str(i),.28,(x,.95,z),PALETTE[i%7],'Neon')
    m.ball('Cushion',(1.3,.6,1.3),(0,.3,0),(150,30,60))
    torus(m,'Dust',1.15,.06,-.2,YELLOW,12,mat='Neon')
    return m

def world_heart_gem(m):
    gem(m,PINK,1.7,1.5,(0,.25,0),'Heart')
    for i in range(8):
        t=radians(i*45);m.ball('Orb'+str(i),.22,(1.25*math.cos(t),.25+.5*math.sin(t*2),1.25*math.sin(t)),[CYAN,YELLOW,PURPLE,GREEN][i%4],'Neon')
    m.ball('Glow',1.8,(0,.25,0),PINK,'Neon',.8)
    return m

def pocket_sun(m):
    m.ball('Sun',1.55,(0,0,0),YELLOW,'Neon')
    m.ball('SunCore',1.35,(0,0,0),ORANGE)
    for i in range(10):
        t=radians(i*36);m.wedge('Ray'+str(i),(.3,.6,.35),(1.0*math.cos(t),1.0*math.sin(t),0),GOLD,(0,0,i*36-90))
    face(m,.05,-.68,.3,.9)
    return m

def collectibles():
    add(L.popcorn(Model('OBJ_C01')) if False else _popcorn(Model('OBJ_C01')))
    add(cookie(Model('OBJ_C02')))
    add(brick(Model('OBJ_C03')))
    add(duck(Model('OBJ_C04')))
    m=Model('OBJ_C05');hexnut(m,'Nut',(0,0,0),1.3,.65);bolt(m,'Bolt',(0,.1,0),.45,1.3,BLUE);add(m)
    add(spool(Model('OBJ_C06')))
    add(sock(Model('OBJ_C07')))
    add(coin(Model('OBJ_C08')))
    m=Model('OBJ_C09');bolt(m,'Bolt',(0,-.1,0),.55,1.7,METAL);m.cyl('Head',1.1,.4,(0,.85,0),DARKMETAL,mat='Metal')
    for i in range(3):m.cyl('Ring'+str(i),.7,.1,(0,-.55+i*.4,0),CYAN,mat='Neon')
    add(m)
    add(pebble(Model('OBJ_C10')))
    add(macaron(Model('OBJ_U01')))
    add(spoon(Model('OBJ_U02')))
    add(die(Model('OBJ_U03')))
    add(robot(Model('OBJ_U04')))
    add(wrench(Model('OBJ_U05')))
    add(magnet(Model('OBJ_U06')))
    m=Model('OBJ_U07');cloud(m,'Cloud',WHITE,(0,0,0),1.05);face(m,.05,-.85,.3,.85);add(m)
    add(pearl(Model('OBJ_U08')))
    add(battery(Model('OBJ_U09')))
    add(foam_star(Model('OBJ_U10')))
    add(cherry(Model('OBJ_R01')))
    add(donut(Model('OBJ_R02')))
    add(marble(Model('OBJ_R03')))
    add(rocket(Model('OBJ_R04')))
    add(gear(Model('OBJ_R05')))
    add(bulb(Model('OBJ_R06')))
    add(remote(Model('OBJ_R07')))
    m=Model('OBJ_R08');gem(m,BLUE,1.7,1.5,(0,.2,0),'Azure');m.ball('Glow',1.6,(0,.2,0),CYAN,'Neon',.82);add(m)
    add(comet(Model('OBJ_R09')))
    add(starmap(Model('OBJ_R10')))
    add(waffle(Model('OBJ_E01')))
    add(cone(Model('OBJ_E02')))
    add(dino(Model('OBJ_E03')))
    add(frame_cube(Model('OBJ_E04')))
    add(mech_heart(Model('OBJ_E05')))
    add(battery(Model('OBJ_E06'),PURPLE,True))
    add(mushroom_lamp(Model('OBJ_E07')))
    m=Model('OBJ_E08');gem(m,BLUE,1.5,1.4,(0,.1,0),'Sapphire');crown(m,1.1,.75);add(m)
    add(planet(Model('OBJ_E09')))
    add(compass(Model('OBJ_E10')))
    m=_popcorn(Model('OBJ_L01'));crown(m,1.15,.9);m.box('Ribbon',(.9,.16,.12),(0,-.35,-.45),RED);add(m)
    add(spoon(Model('OBJ_L02'),GOLD,True))
    add(duck(Model('OBJ_L03'),GOLD,ORANGE,RED,True))
    add(robot(Model('OBJ_L04'),PURPLE,GOLD,True))
    add(key(Model('OBJ_L05')))
    add(engine(Model('OBJ_L06')))
    add(cloud_chair(Model('OBJ_L07')))
    add(sun_gem(Model('OBJ_L08')))
    add(satellite(Model('OBJ_L09')))
    add(aurora(Model('OBJ_L10')))
    add(crystal_star(Model('OBJ_M01')))
    add(cake(Model('OBJ_M02')))
    add(duck(Model('OBJ_M03'),PURPLE,CORAL,PINK,False,True))
    add(dino(Model('OBJ_M04'),CYAN,True))
    m=Model('OBJ_M05');heart(m,'Heart',RED,(0,.1,0),1.15,'Neon');m.ball('Core',.6,(0,.2,-.3),WHITE,'Neon')
    for i,pl in enumerate(['xz','xy']):torus(m,'Ring'+str(i),1.35,.08,.1,GOLD,14,plane=pl,mat='Metal')
    add(m)
    add(infinity_nut(Model('OBJ_M06')))
    add(jewel_crown(Model('OBJ_M07')))
    add(world_heart_gem(Model('OBJ_M08')))
    add(pocket_sun(Model('OBJ_M09')))
    add(core(Model('OBJ_M10')))
    add(bust(Model('OBJ_M11')))
    add(plush(Model('OBJ_M12')))

def _popcorn(m):
    m.ball('Kernel',(1.1,.95,1.1),(0,0,0),(250,225,160))
    for i,(p,s) in enumerate([((-.42,.3,-.1),.85),((.32,.4,-.22),1.0),((.45,-.1,.3),.8),((-.25,.1,.45),.9),((0,.7,.15),.78)]):m.ball('Puff'+str(i),s,p,CREAM)
    m.ball('Caramel',(.5,.25,.45),(.25,.55,-.4),ORANGE)
    face(m,.05,-.62,.26,.8)
    return m

def main():
    del MODELS[:]
    collectibles();L.vacuum_chassis();L.modules();L.decor()
    expected={a['id'] for a in L.DESIGN['assets'] if a['type'] in ('collectible','vacuum_chassis','nozzle','tank')}
    assert expected.issubset({m['id'] for m in MODELS}),expected-{m['id'] for m in MODELS}
    assert len(MODELS)==89,len(MODELS)
    assert len({m['id'] for m in MODELS})==len(MODELS)
    OUT.mkdir(parents=True,exist_ok=True)
    path=OUT/'models.json'
    path.write_text(json.dumps({'models':MODELS},ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    print('Authored',len(MODELS),'models;',sum(len(m['parts']) for m in MODELS),'parts ->',path)

if __name__=='__main__':main()
