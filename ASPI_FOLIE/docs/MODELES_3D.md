# ASPI FOLIE — intégrer tes modèles 3D

La version artistique embarque des modèles Roblox pour les objets, aspirateurs, modules et décors. Ils sont décrits dans `assets3d/models.json` et intégrés au fichier de jeu par `tools/build_place.py`. Les formes de secours restent disponibles si un modèle manque. Tu peux remplacer progressivement ces assets sans réécrire la collecte, les prix ou les sauvegardes.

Depuis la version 4.0, `tools/restyle_models.py` (après `stylize_models.py`) retire les visages dessinés sur les objets, approfondit les couleurs et promeut les matériaux (or et acier en Metal, cristaux en Glass) : marqueur `style = aspi-premium-v4`, rejouable sans effet. Dans la maison, les objets sont posés directement au sol (plus de plaques) à 1,7× leur taille (`LOOT_SCALE`) et reçoivent une aura selon la rareté : rien pour un Commun ; anneau néon et lumière (Inhabituel) ; runes tournantes (Rare) ; colonne de lumière et étiquette (Épique) ; orbes en orbite et étincelles (Légendaire) ; halo incliné (Mythique). Le client ajoute particules, flottement et rotation. Pour remplacer un objet par un MeshPart importé, garde son identifiant et son `PrimaryPart` : `World.lua` normalise la taille et ajoute l'aura automatiquement.

## Ce que le jeu sait charger

Le chargeur de `src/server/World.lua` utilise des objets **Model ou BasePart déjà présents dans Roblox Studio**. Un `MeshPart` est accepté ; un `Model` peut contenir plusieurs pièces et meshes. Le programme ne lit pas directement un fichier Meshy `.glb`, `.fbx` ou `.obj` au lancement : importe d'abord ton fichier avec les outils 3D de Studio, puis range le résultat dans les dossiers ci-dessous.

Crée cette structure dans l'Explorateur de Studio **hors du mode Play**. Les noms et majuscules doivent être exacts.

| Dossier dans Studio | Nom du modèle | Utilisation |
|---|---|---|
| `ServerStorage/AspiCustomAssets/Objects` | ID d'objet, par exemple `OBJ_C01` | Objet à aspirer dans la salle et dans les contrats |
| `ServerStorage/AspiCustomAssets/VacuumBodies` | ID de châssis, par exemple `ASP_01` | Corps principal de l'aspirateur, fixé dans le dos |
| `ServerStorage/AspiCustomAssets/Modules` | ID de module, par exemple `MOD_02` | Embout tenu en main ou petit module de cuve fixé au dos, selon le catalogue |
| `ServerStorage/AspiCustomAssets/Decor` | `DEC_MADO`, `DEC_TROPHY`, `DEC_STATUE` | Mado derrière son comptoir, trophée du hall, statue du champion (buste Meshy importé, voir [IMPORT_MESHY.md](IMPORT_MESHY.md)). Les anciennes sculptures `DEC_GOU`…`DEC_COS` ne sont plus posées : chaque pièce est meublée par `World.lua`. |

Si les dossiers n'existent pas, le jeu les crée au lancement. Pour conserver tes importations dans le fichier de jeu, crée-les dans Studio avant Play ou reporte tes modifications dans le mode édition après avoir arrêté le test. Une modification effectuée uniquement pendant Play n'est pas un moyen d'enregistrer ton modèle dans le projet.

Chaque ID désigne **un seul enfant direct** du dossier concerné. Place les pièces de cet objet dans un Model unique ; évite deux enfants portant le même ID. Les sous-dossiers de rangement entre `Objects` et un modèle ne sont pas recherchés.

## Premier remplacement : le popcorn

1. Importe ou construis un grain de popcorn dans Studio.
2. S'il comporte plusieurs pièces, regroupe-les en un `Model`. Garde ses textures et ses matériaux sur les meshes.
3. Nomme le modèle `OBJ_C01`.
4. Place-le dans `ServerStorage/AspiCustomAssets/Objects`.
5. Enregistre le fichier Studio, puis lance Play.
6. Vérifie le grain de popcorn personnel placé devant le nouveau joueur et les exemplaires qui apparaissent dans le secteur goûter.

Le jeu clone ton modèle. Il ajoute lui-même les données de niveau, rareté, valeur, volume, propriétaire et expiration. **Ne crée pas de script de récompense ni de détection de contact dans ton asset.** Les règles de collecte restent dans les modules serveur.

Un modèle absent, vide, non clonable ou d'une classe incompatible utilise le visuel procédural de secours. Vérifie que `Archivable` autorise le clonage sur le modèle importé.

## IDs et source de vérité

La liste qui gouverne effectivement le jeu est `src/shared/Catalog.lua` :

- `Items` contient les 62 objets, leurs IDs et leur champ `size`.
- `Chassis` contient les sept corps d'aspirateur.
- `Modules` contient les douze modules et leur `kind` : `nozzle` ou `tank`.
- `Cosmetics` contient les objets de collection cosmétique.

`design/assets.json` conserve la spécification artistique initiale et les prompts de création. `design/balance.json` conserve les hypothèses de conception. Une modification d'un de ces JSON ne change pas automatiquement le jeu : le catalogue Lua et les services constituent l'implémentation de cette version.

| Châssis | Nom | Disponible à partir du niveau |
|---|---|---:|
| `ASP_01` | Poussi-Pouf | 1 |
| `ASP_02` | Turbo Biscotte | 5 |
| `ASP_03` | Bazar 300 | 10 |
| `ASP_04` | Ouragan de salon | 15 |
| `ASP_05` | Coffre-Turbo | 20 |
| `ASP_06` | Comète Express | 25 |
| `ASP_07` | Grand Dévore-bazar | 30 |

Le corps correspondant au niveau le plus élevé atteint est choisi automatiquement. Remplacer `ASP_01` ne remplace donc pas les corps des niveaux supérieurs.

## Taille, centre et orientation

Le chargeur calcule une boîte englobante des pièces visibles, conserve leurs proportions et adapte sa plus grande dimension. Il recentre ensuite cette boîte par translation et crée une origine explicite. Les axes artistiques sont conservés même si la PrimaryPart source est tournée. Un pivot importé très éloigné du mesh n'est donc pas utilisé comme point d'accroche final.

| Asset | Plus grande dimension après normalisation | Placement |
|---|---:|---|
| Objet à aspirer | `Catalog.Items[id].size`, borné entre 0,5 et 4 studs | Bas visible à environ 0,14 stud du sol, indépendamment de l'origine logique de capture |
| Corps d'aspirateur | 2,25 studs | Derrière `UpperTorso`, ou `Torso` pour un avatar R6 |
| Embout personnalisé | 1,55 stud | À la main droite, ou au torse si cette pièce n'existe pas |
| Module de cuve personnalisé | 1,1 stud | Sur la partie inférieure arrière du corps d'aspirateur |
| `DEC_MADO` | 6,5 studs | Derrière le comptoir du hall, pieds au sol |
| `DEC_STATUE` | 6,5 studs | Sur le socle de droite du hall des champions, tourné vers l'entrée |
| `DEC_TROPHY` | 4,5 studs | Sur le socle de gauche du hall des champions |

Ne laisse pas dans le Model un socle de présentation visible, un repère lointain ou une pièce de collision opaque géante : ils participent à la boîte englobante et peuvent rendre le mesh principal minuscule. Les pièces entièrement transparentes sont ignorées pour la normalisation visuelle. Nettoie néanmoins les éléments inutiles avant intégration.

L'orientation visuelle de ton modèle est conservée. Pour l'équipement, les axes locaux attendus sont : **Y vers le haut, Z positif vers l'arrière du personnage, Z négatif vers l'avant**. Oriente la bouche d'un embout vers Z négatif. Pour le corps, la face décorée visible de dos doit regarder vers Z positif. Les inclinaisons des mains suivent ensuite l'animation de l'avatar.

La `PrimaryPart` est facultative dans l'asset source : si elle manque, le chargeur prend la première BasePart trouvée puis crée son origine normalisée. Fournir un Model propre reste préférable. Les modèles sont utilisés comme des accessoires rigides ; aucune animation de squelette importé ou système de ressorts n'est piloté par cette version.

## Corps, embouts et cuves

Prépare `VacuumBodies/ASP_XX` comme le corps seul : le jeu ajoute la poignée/embout, un tuyau simplifié et le module équipé. Évite d'intégrer une seconde main, un personnage ou un long tuyau complet dans le mesh du corps.

Les `MOD_01` à `MOD_06` sont des embouts : leur modèle remplace la pièce tenue en main. Les `MOD_07` à `MOD_12` sont des cuves : leur modèle apparaît comme un accessoire compact monté sur le dos. Pour cette version, crée donc ces modèles de cuve comme des ajouts au corps principal, pas comme un second aspirateur complet.

Le profil possède actuellement **un seul emplacement de module équipé**. Le visuel importé ne crée pas un emplacement supplémentaire. Sans modèle personnalisé, l'embout conserve sa forme de secours et une cuve équipée ajoute une petite pièce visible sur le corps.

Les 48 variantes cosmétiques ajoutent chacune une combinaison distincte de couleurs, motif, symbole et numéro de collection sur une plaque arrière et une plaque supérieure. Certains motifs ajoutent aussi un sticker sur l'embout. Ces éléments fonctionnent sur les corps procéduraux et les modèles personnalisés, sans repeindre ni remplacer leurs matériaux. Le corps procédural conserve en plus une couleur de base variable. Les catégories issues de la conception initiale nommées « traînée » ou « emote » sont présentées ici comme des motifs/insignes statiques : elles ne déclenchent pas une animation de personnage ni un émetteur de particules. Il n'existe pas de dossier de remplacement de modèles par ID cosmétique.

## Ce qui est ajusté automatiquement

Sur chaque clone, le chargeur supprime les scripts, modules de code, joints, contraintes, invites d'interaction, détecteurs de clic et sons présents dans la source. Il désactive les collisions, contacts et requêtes physiques sur toutes les pièces visuelles.

Les objets de la salle sont ancrés. Les pièces de l'aspirateur sont non ancrées, sans masse et fixées au torse ou à la main par des `WeldConstraint` créées par le jeu. Elles ne doivent pas pousser le personnage ni modifier son déplacement. Le programme ne modifie pas le modèle source dans ServerStorage.

Le disque de rareté et les étiquettes des objets de rareté élevée sont ajoutés par le jeu. Ne les dessine pas directement dans le mesh. Les étiquettes ne sont affichées qu'à proximité, et les pièces ordinaires n'ajoutent pas une enseigne permanente à chaque objet.

Le modèle seul ne change jamais la valeur, la rareté, les probabilités, le niveau requis ou le temps d'aspiration. Pour ajuster ces règles, modifie le catalogue et vérifie les tests économiques correspondants.

## Lisibilité et performance

La salle peut contenir 120 objets publics, auxquels s'ajoutent les objets d'accueil et ceux des pistes de contrat. Privilégie donc des silhouettes simples, peu de pièces, des meshes légers et des textures adaptées à une petite taille à l'écran. Évite les effets de particules permanents sur chaque objet.

Le style visé est celui du jouet : volumes épais, détails lisibles d'en haut, couleurs contrastées, matériaux principalement mats. Les détails minuscules et les surfaces très transparentes deviennent difficiles à lire avec la caméra plongeante. Les textures doivent être disponibles dans l'expérience publiée, et pas uniquement visibles dans un environnement local de création.

## Contrôle avant de remplacer toute la collection

Teste d'abord un objet commun, un objet rare et `ASP_01` :

- L'objet apparaît à la bonne échelle, sans géométrie flottant loin de son centre.
- Son highlight, son nom et son niveau restent lisibles.
- La capture augmente l'inventaire une seule fois ; la vente fonctionne toujours chez Mado.
- Le personnage marche et tourne sans être bloqué par son aspirateur.
- L'aspirateur reste attaché après une réapparition et une amélioration.
- Une cuve personnalisée se place sur le dos, un embout dans la main.
- Deux joueurs voient le même objet disparaître après sa capture par un seul joueur.
- Le jeu reste fluide sur le téléphone cible lorsque la salle est remplie.

Ces contrôles visuels et physiques doivent être exécutés dans Roblox Studio puis sur les appareils visés. Les vérifications du code livrées avec le projet ne remplacent pas cette recette.

## Limites de l'importeur actuel

La structure architecturale, les sols, les murs bas et le comptoir restent construits dans `World.lua`. Mado, la statue du champion et le trophée utilisent les remplacements du dossier `Decor` ; le mobilier des pièces est construit par `World.lua`. Le chargeur ne télécharge pas d'asset Meshy, ne convertit pas un fichier 3D et ne publie pas tes meshes sur Roblox. Il monte uniquement les assets déjà intégrés au jeu.

Au démarrage, 60 clones statiques centrés sont créés sous `ReplicatedStorage/AspiPreviews` pour les vignettes de l'interface. Leur nom est l'ID de l'objet, leur dimension maximale est de deux studs. Modifie la source `ServerStorage`, pas ces aperçus transitoires. Les aperçus n'ont aucune logique de collecte.

Les changements du modèle source s'appliquent aux futurs clones. Pour contrôler proprement une modification de visuel, arrête et relance Play plutôt que de conserver les anciens objets de la partie en cours.

## Aperçu géométrique de la salle

`tools/export_room.lua` exécute la construction réelle de `World.Build` sous l'adaptateur moteur `tests/roblox_mock.lua` et produit `art/room_geometry.json` (plus de 4 000 pièces : maison, hall, coffre, échantillon d'objets). `tools/render_room.py` en tire les aperçus `art/ASPI_FOLIE_maison_*.png`. Il sert au rendu hors ligne de la disposition et des volumes ; les textes des interfaces, la lumière Roblox, les collisions, le réseau et les animations ne sont pas simulés. Cet aperçu ne constitue pas une capture de Roblox Studio ni une validation du moteur.
