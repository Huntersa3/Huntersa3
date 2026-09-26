#!/usr/bin/env python3
"""Build Roblox native models and a complete source-embedded place.
All geometry is authored locally. No dynamic external require or mesh dependency.
"""
from pathlib import Path
import copy
import hashlib
import json
import math
import xml.etree.ElementTree as ET

ROOT=Path(__file__).resolve().parents[1]
DIST=ROOT/'dist'
MATERIALS={'SmoothPlastic':272,'Plastic':256,'Neon':288,'Wood':512,'Metal':1088,'Glass':1568,'Fabric':1312,'ForceField':1584}

def lua(value):
    if value is None:return 'nil'
    if isinstance(value,bool):return 'true' if value else 'false'
    if isinstance(value,str):return json.dumps(value,ensure_ascii=False)
    if isinstance(value,(int,float)):
        assert math.isfinite(value)
        return str(value)
    if isinstance(value,list):return '{'+','.join(lua(v) for v in value)+'}'
    return '{'+','.join('['+lua(k)+']='+lua(v) for k,v in value.items())+'}'

def rotation(degrees):
    x,y,z=[math.radians(v) for v in degrees]
    cx,sx,cy,sy,cz,sz=math.cos(x),math.sin(x),math.cos(y),math.sin(y),math.cos(z),math.sin(z)
    return [[cy*cz,-cy*sz,sy],[cx*sz+sx*sy*cz,cx*cz-sx*sy*sz,-sx*cy],[sx*sz-cx*sy*cz,sx*cz+cx*sy*sz,cx*cy]]

class Document:
    def __init__(self):
        self.root=ET.Element('roblox',{'version':'4'})
        ET.SubElement(self.root,'External').text='null';ET.SubElement(self.root,'External').text='nil'
        self.nodes={};self.counter=0
    def item(self,path,kind='Folder'):
        assert path not in self.nodes,'Duplicate path '+path
        parent,_,name=path.rpartition('/')
        self.counter+=1
        element=ET.SubElement(self.nodes[parent] if parent else self.root,'Item',{'class':kind,'referent':f'RBX{self.counter}'})
        ET.SubElement(element,'Properties')
        self.prop(element,'string','Name',name);self.nodes[path]=element;return element
    def prop(self,item,kind,name,value):
        e=ET.SubElement(item.find('Properties'),kind,{'name':name})
        if isinstance(value,dict):
            for k,v in value.items():ET.SubElement(e,k).text=str(v)
        else:e.text=str(value)
        return e
    def part(self,path,data,offset=(0,0,0),factor=1,collide=False):
        shape=data['shape'];p=self.item(path,{'wedge':'WedgePart','cornerwedge':'CornerWedgePart'}.get(shape,'Part'))
        self.prop(p,'Vector3','size',dict(zip('XYZ',[v*factor for v in data['size']])))
        frame=dict(zip('XYZ',[v*factor+o for v,o in zip(data['position'],offset)]))
        for i,row in enumerate(rotation(data.get('rotation',[0,0,0]))):
            for j,value in enumerate(row):frame[f'R{i}{j}']=round(value,12)
        self.prop(p,'CoordinateFrame','CFrame',frame)
        c=data['color'];self.prop(p,'Color3uint8','Color3uint8',(255<<24)|(int(c[0])<<16)|(int(c[1])<<8)|int(c[2]))
        self.prop(p,'token','Material',MATERIALS[data.get('material','SmoothPlastic')])
        if shape not in ('wedge','cornerwedge'):self.prop(p,'token','shape',{'sphere':0,'box':1,'cylinder':2}[shape])
        for key,val in {'Anchored':True,'CanCollide':collide,'CanTouch':False,'CanQuery':collide,'Massless':True,'CastShadow':True}.items():self.prop(p,'bool',key,str(val).lower())
        self.prop(p,'float','Transparency',data.get('transparency',0))
        self.prop(p,'token','TopSurface',0);self.prop(p,'token','BottomSurface',0)
        return p
    def model(self,path,definition,offset=(0,0,0),factor=1):
        model=self.item(path,'Model');first=None
        for index,data in enumerate(definition['parts']):
            name=f"{index+1:02d}_"+data.get('name','Part').replace('/','_')
            part=self.part(path+'/'+name,data,offset,factor)
            if first is None:first=part
        assert first is not None
        self.prop(model,'Ref','PrimaryPart',first.attrib['referent'])
        return model
    def write(self,path):
        ET.indent(self.root,space='  ')
        ET.ElementTree(self.root).write(path,encoding='utf-8',xml_declaration=True)


def scripts():
    result={}
    for area,location in [('shared','ReplicatedStorage/AspiShared'),('server','ServerScriptService/AspiServer'),('client','StarterPlayer/StarterPlayerScripts')]:
        for file in sorted((ROOT/'src'/area).glob('*.lua')):
            name=file.name;kind='ModuleScript'
            if name.endswith('.server.lua'):name=name[:-11];kind='Script'
            elif name.endswith('.client.lua'):name=name[:-11];kind='LocalScript'
            else:name=name[:-4]
            result[location+'/'+name]=(kind,str(file.relative_to(ROOT)))
    return result


def build():
    DIST.mkdir(exist_ok=True)
    manifest=json.loads((ROOT/'assets3d/models.json').read_text())
    expected={a['id'] for a in json.loads((ROOT/'design/assets.json').read_text())['assets'] if a['type'] in ['collectible','vacuum_chassis','nozzle','tank']}
    assert expected <= {m['id'] for m in manifest['models']}
    (ROOT/'src/server/AssetManifest.lua').write_text('-- Generated authored geometry; regenerate with tools/build_place.py.\nreturn '+lua(manifest)+'\n')
    d=Document()
    for service in ['Workspace','ReplicatedStorage','ServerScriptService','ServerStorage','StarterPlayer','Lighting','SoundService']:
        d.item(service,service)
    d.prop(d.nodes['Workspace'],'float','Gravity',196.2)
    d.prop(d.nodes['Workspace'],'float','FallenPartsDestroyHeight',-80)
    d.prop(d.nodes['Workspace'],'bool','StreamingEnabled','false')
    d.prop(d.nodes['Lighting'],'float','ClockTime',13.5)
    d.prop(d.nodes['Lighting'],'token','Technology',3)  # ShadowMap: soft shadows + Neon/Bloom glow on phones
    d.prop(d.nodes['Lighting'],'float','Brightness',2)
    d.prop(d.nodes['Lighting'],'Color3','Ambient',{'R':.38,'G':.40,'B':.44})
    d.prop(d.nodes['Lighting'],'Color3','OutdoorAmbient',{'R':.6,'G':.64,'B':.7})
    for path in ['ReplicatedStorage/AspiShared','ServerScriptService/AspiServer','ServerStorage/AspiCustomAssets']:d.item(path)
    d.item('StarterPlayer/StarterPlayerScripts','StarterPlayerScripts')
    for category in ['Objects','VacuumBodies','Modules','Decor']:d.item('ServerStorage/AspiCustomAssets/'+category)
    for model in manifest['models']:d.model('ServerStorage/AspiCustomAssets/'+model['category']+'/'+model['id'],model)
    script_files=scripts()
    for path,(kind,relative) in script_files.items():
        node=d.item(path,kind)
        d.prop(node,'ProtectedString','Source',(ROOT/relative).read_text())
        if kind!='ModuleScript':d.prop(node,'bool','Disabled','false')
    # Authoring gallery makes every shipped model directly inspectable in edit
    # mode. Main removes it on Play before constructing the real gameplay room.
    d.item('Workspace/AspiArtReview','Model')
    plane={'shape':'box','size':[126,1,106],'position':[0,-1,0],'color':[29,43,62]}
    d.part('Workspace/AspiArtReview/ReviewFloor',plane,collide=True)
    for index,model in enumerate(manifest['models']):
        x=(index%10-4.5)*12;z=(index//10-4)*11
        factor=2.5 if model['category']=='Objects' else 1.4
        d.model('Workspace/AspiArtReview/'+model['id'],model,(x,2,z),factor)
    target=DIST/'ASPI_FOLIE_v4.0.rbxlx';d.write(target)
    pack=Document();pack.item('AspiCustomAssets')
    for category in ['Objects','VacuumBodies','Modules','Decor']:pack.item('AspiCustomAssets/'+category)
    for model in manifest['models']:pack.model('AspiCustomAssets/'+model['category']+'/'+model['id'],model)
    pack.write(DIST/'ASPI_FOLIE_Modeles_3D.rbxmx')
    parsed=ET.parse(target);found={};referents=set()
    def visit(item,prefix=''):
        ref=item.attrib['referent'];assert ref not in referents;referents.add(ref)
        props=item.find('Properties');name=props.find("string[@name='Name']").text;path=prefix+name
        source=props.find("ProtectedString[@name='Source']")
        if source is not None:found[path]=source.text or ''
        for child in item.findall('Item'):visit(child,path+'/')
    for service in parsed.getroot().findall('Item'):visit(service)
    assert set(found)==set(script_files)
    for ref in parsed.findall('.//Ref'):
        assert ref.text=='null' or ref.text in referents,'Dangling model reference'
    hashes={}
    for path,(_,relative) in script_files.items():
        raw=(ROOT/relative).read_text();assert found[path]==raw
        hashes[relative]=hashlib.sha256(raw.encode()).hexdigest()
    hashes['assets3d/models.json']=hashlib.sha256((ROOT/'assets3d/models.json').read_bytes()).hexdigest()
    (DIST/'source_manifest.json').write_text(json.dumps(hashes,indent=2)+'\n')
    result={'place':str(target),'scripts':len(script_files),'models':len(manifest['models']),'template_parts':sum(len(m['parts']) for m in manifest['models']),'bytes':target.stat().st_size,'validation':'XML parsed; source roundtrip exact; model references valid. Roblox Studio execution pending.'}
    (DIST/'build_report.json').write_text(json.dumps(result,indent=2)+'\n');print(json.dumps(result))
    return target
if __name__=='__main__':build()
