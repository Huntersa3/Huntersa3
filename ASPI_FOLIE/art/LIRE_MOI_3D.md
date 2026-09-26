# ASPI FOLIE — éléments 3D

Ce dossier contient **89 modèles originaux**, construits avec
**1390 pièces**. Les exports individuels totalisent
**206 052 triangles** (tous les modèles cumulés, pas une scène de jeu).

- `glb/Objects/` : les 60 objets de collection, identifiants identiques au catalogue.
- `glb/VacuumBodies/` : les châssis d'aspirateurs.
- `glb/Modules/` : les buses et réservoirs.
- `glb/Decor/` : Mado, le trophée et les anciennes sculptures de secteur (non posées en 4.0).
- `imports/` : le buste Meshy « dents d'or » réduit à 9 000 triangles, prêt pour l'importeur Studio (voir `docs/IMPORT_MESHY.md`).
- `ASPI_FOLIE_maison_*.png` : aperçus hors ligne de la maison v4 (`tools/export_room.lua` + `tools/render_room.py`).
- `ASPI_FOLIE_catalogue_3D.glb` : galerie unique, espacée en grille et normalisée
  pour inspection. Utiliser les GLB individuels pour conserver l'échelle originale.
- `ASPI_FOLIE_*.png` : planches rendues depuis la géométrie fournie.
- `previews/` : aperçu PNG transparent de chaque modèle.
- `asset_report.json` : dimensions, nombre de pièces, sommets et triangles par ID.

Les modèles sont déjà intégrés au fichier Roblox sous forme de pièces natives.
Il n'est pas nécessaire d'importer ou de téléverser ces GLB pour jouer.
Les GLB permettent de les ouvrir ou de les modifier dans un logiciel 3D externe.

## Conventions

`assets3d/models.json` est la source commune du jeu, des exports et des aperçus.
Les solides sont des boîtes, ellipsoïdes, cylindres et prismes triangulaires.
Aucune texture ni référence à un asset externe n'est nécessaire.
Les matériaux Roblox sont adaptés aux matériaux PBR glTF : leur rendu final
varie avec le logiciel et son éclairage. Les couleurs sont converties de sRGB
vers les facteurs linéaires attendus par glTF.

Unité des GLB individuels : **1 unité = 1 stud Roblox**, axe Y vertical.
Le cylindre est orienté sur son axe local X. Les rotations utilisent Rx × Ry × Rz.
Les transformations sont appliquées aux positions et normales des sommets.
Les aperçus d'atelier utilisent un éclairage directionnel et des ombres simulées ;
ils représentent les modèles livrés, pas une capture de Roblox Studio.

## Régénérer

Depuis le dossier du projet, avec Python 3, NumPy et Pillow :

```bash
python3 tools/generate_models.py
python3 tools/stylize_models.py
python3 tools/restyle_models.py
python3 tools/export_models.py
python3 tools/render_models.py
```

L'export vérifie les en-têtes GLB 2.0, les bornes des buffers et des accessors,
les coordonnées finies, les ID uniques et les surfaces des triangles.
Une inspection dans Roblox Studio reste nécessaire pour vérifier l'éclairage,
les silhouettes en jeu et la lisibilité sur téléphone.
