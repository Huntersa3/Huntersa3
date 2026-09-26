from pathlib import Path
import json,math
ROOT=Path(__file__).resolve().parents[1]
source=ROOT/'design'
if not source.exists():
 source.mkdir()
 for f in ['assets.json','balance.json']:(source/f).write_bytes((ROOT.parent/'aspi_work'/f).read_bytes())
a=json.loads((source/'assets.json').read_text());b=json.loads((source/'balance.json').read_text())
def rgb(h):return [round(int(h[i:i+2],16)/255,5) for i in (1,3,5)]
names=['Commun','Inhabituel','Rare','Épique','Légendaire','Mythique'];ids=['common','uncommon','rare','epic','legendary','mythic'];colors=['#B7C6CE','#63C995','#56AFFF','#B480FF','#FFD66D','#FF829E']
rarities=[dict(id=r,name=n,color=rgb(c),ttl=t) for r,n,c,t in zip(ids,names,colors,b['world_object_ttl_seconds'])]
items={};order=[]
for x in a['assets']:
 if x['type']!='collectible':continue
 ri=ids.index(x['rarity_id'])
 shape='gem' if ri>=2 else 'sphere' if any(v in x['mesh_family'] for v in ['snack','sphere','rounded']) else 'block'
 if 'star' in x['mesh_family'] or 'Étoile' in x['name_fr']:shape='star'
 items[x['id']]=dict(id=x['id'],name=x['name_fr'],rarity=ids[ri],rarityIndex=ri+1,sector=x['sector'],minLevel=x['min_level'],value=x['value_coins'],volume=x['volume'],captureSeconds=x['capture_seconds_base'],size=x['max_dimension_studs'],color=rgb(colors[ri]),shape=shape)
 order.append(x['id'])
# The design bible includes later mechanics. Publish only effects actually used
# by Core/Main in this playable release; appearance-only modules grant no stats.
effects={'MOD_02':{'rangeMultiplier':1.2,'coneMultiplier':.8},'MOD_03':{'coneMultiplier':1.2,'captureMultiplier':1/.9},'MOD_04':{'coneMultiplier':.75},'MOD_05':{'rangeMultiplier':.9,'captureSlowdownMultiplier':.85},'MOD_08':{'capacityMultiplier':1.2,'walkSpeedMultiplier':.95},'MOD_09':{'capacityMultiplier':.85,'walkSpeedMultiplier':1.05},'MOD_12':{'capacityMultiplier':1.1,'walkSpeedMultiplier':.97}}
descriptions={
 'MOD_01':"Embout de départ : aspiration standard, sans bonus.",
 'MOD_02':"Portée +20 %, cône d’aspiration −20 %. Ne traverse pas les obstacles.",
 'MOD_03':"Cône d’aspiration +20 %, vitesse d’aspiration −10 %. Un seul objet aspiré à la fois.",
 'MOD_04':"Cône d’aspiration réduit de 25 % : le ciblage automatique se concentre devant toi.",
 'MOD_05':"Ralentissement pendant l’aspiration réduit de 15 %, portée −10 %.",
 'MOD_06':"Embout décoratif. Change l’apparence de ton aspirateur, sans bonus de puissance ou de souffle.",
 'MOD_07':"Cuve de départ : capacité standard du niveau de ton aspirateur.",
 'MOD_08':"Capacité +20 %, vitesse de déplacement −5 %. Capacité arrondie à l’entier supérieur.",
 'MOD_09':"Vitesse de déplacement +5 %, capacité −15 %. Aucun bonus de vitesse d’aspiration.",
 'MOD_10':"Cuve décorative. Change l’apparence de ton aspirateur, sans attraction ni collecte supplémentaire.",
 'MOD_11':"Cuve décorative. Change l’apparence de ton aspirateur, sans bonus de collecte ou de vente.",
 'MOD_12':"Capacité +10 %, vitesse de déplacement −3 %. Capacité arrondie à l’entier supérieur.",
}
modules={}
for x in a['assets']:
 if x['type'] in ['nozzle','tank']:
  modules[x['id']]=dict(id=x['id'],name=x['name_fr'],minLevel=x['min_level'],cost=x['cost_coins'],kind=x['type'],effect=effects.get(x['id'],{}),description=descriptions[x['id']])
levels=[dict(level=x['level'],cost=x['upgrade_coin_cost'],cumulative=x['cumulative_coin_cost'],power=x['power'],capacity=x['capacity_units'],range=x['range_studs']) for x in b['levels']]
cosmetics=[dict(id=x['id'],name=x['name'],rarityIndex=ids.index(x['rarity_id'])+1,kind=x['category'],duplicateThreads=x['duplicate_threads'],craftThreads=x['craft_threads']) for x in b['packs']['cosmetics']]
# Rooms (formerly sectors). Six themed rooms in a 3 x 2 grid plus the vault
# behind the observatory. Colours are saturated 'simulator' pads.
sectors=[]
sectorcolors={'GOU':'#FFB347','JOU':'#5DD3FF','ATE':'#FF8A5B','SAL':'#7BE495','TRE':'#FFD84D','COS':'#B48CFF','VAU':'#FF5E9E'}
sectoricons={'GOU':'🍪','JOU':'🧸','ATE':'🔧','SAL':'🛋️','TRE':'🏆','COS':'🪐','VAU':'💎'}
sectordesc={'GOU':'Goûters et miettes : parfait pour débuter.','JOU':'Jouets et briques : premières raretés.','ATE':'Vis, écrous et robots bricolés.','SAL':'Coussins, lampes et objets douillets.','TRE':'Le musée : cœurs mécaniques et gemmes.','COS':'Planètes, satellites et étoiles.','VAU':'Chances truquées : uniquement du rare ou mieux !'}
layout={'GOU':(-52,26),'JOU':(0,26),'ATE':(52,26),'SAL':(-52,-26),'TRE':(0,-26),'COS':(52,-26),'VAU':(0,-78)}
for s in a['sectors']:
 x,z=layout[s['id']]
 sectors.append(dict(id=s['id'],name=s['name_fr'],minLevel=s['recommended_level'],color=rgb(sectorcolors[s['id']]),x=x,z=z,icon=sectoricons[s['id']],description=sectordesc[s['id']],vault=s['id']=='VAU'))
chassis=[dict(id=x['id'],name=x['name_fr'],minLevel=x['min_level']) for x in a['assets'] if x['type']=='vacuum_chassis']
bags=[dict(tier=x['tier'],id='BAG_%02d'%x['tier'],name=x['name'],capacity=x['capacity'],cost=x['cost']) for x in b['bags']]
data=dict(ProfileVersion=3,Items=items,ItemOrder=order,Levels=levels,Modules=modules,ModuleOrder=list(modules),Cosmetics=cosmetics,RarityWeights=b['world_spawn_rarity_probabilities'],VaultWeights=b['vault_spawn_rarity_probabilities'],Rarities=rarities,Sectors=sectors,Chassis=chassis,Bags=bags,DuplicateThreads=b['packs']['duplicate_threads_by_tier'])
def lua(v,level=0):
 pad='    '*level
 if v is None:return 'nil'
 if v is True:return 'true'
 if v is False:return 'false'
 if isinstance(v,str):return json.dumps(v,ensure_ascii=False)
 if isinstance(v,(int,float)):assert math.isfinite(v);return repr(v)
 if not v:return '{}'
 if isinstance(v,list):return '{\n'+',\n'.join(pad+'    '+lua(x,level+1) for x in v)+'\n'+pad+'}'
 return '{\n'+',\n'.join(pad+'    ['+lua(k)+'] = '+lua(x,level+1) for k,x in v.items())+'\n'+pad+'}'
(ROOT/'src/shared/Catalog.lua').write_text('-- ASPI FOLIE v3 - generated from the design data. No external assets required.\nreturn '+lua(data)+'\n')
print('Catalog generated:',len(items),'objects,',len(levels),'levels,',len(cosmetics),'cosmetics')
