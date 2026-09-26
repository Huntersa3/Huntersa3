# Importer un modèle Meshy (GLB) dans ASPI FOLIE

Le jeu charge ses modèles depuis `ServerStorage/AspiCustomAssets` (voir [MODELES_3D.md](MODELES_3D.md)). Un fichier `.glb` ne se charge pas tout seul au lancement : il faut l'importer une fois dans Roblox Studio, puis ranger le `MeshPart` obtenu dans le bon dossier. Le code fait le reste (taille, socle, aura, rareté).

## Le buste aux dents d'or (livré)

Le dossier `art/imports/` contient le buste généré avec Meshy, préparé pour Studio :

| Fichier | Contenu |
|---|---|
| `OBJ_M11_buste_dents_or_9k.glb` | Maillage réduit à 9 000 triangles, matériau or (métallique), 3,4 studs de haut, 1 unité = 1 stud |
| `OBJ_M11_buste_dents_or_9k.obj` | Le même maillage au format OBJ (au cas où l'importeur refuse le GLB) |
| `OBJ_M11_buste_dents_or_apercu.png` | Aperçu du maillage réduit |

Le fichier Meshy d'origine (317 000 triangles, textures 2K) dépasse la limite de triangles par maillage de l'importeur Roblox. La version réduite garde la silhouette (grandes oreilles, nez, dents en avant, col) et se colore en or par le matériau Roblox **Metal**, ce qui correspond au style « statue d'or » du hall des champions. La texture n'est donc pas nécessaire.

## Étapes dans Roblox Studio

1. Ouvre `ASPI_FOLIE_v4.0.rbxlx`, **hors du mode Play**.
2. Menu **Fichier → Importer 3D** (ou l'onglet *Avatar/Importer 3D*), choisis `art/imports/OBJ_M11_buste_dents_or_9k.glb`.
3. Dans la fenêtre d'import, laisse l'échelle à 1, décoche « Insérer avec un socle » si l'option apparaît, puis **Importer**. Studio ajoute un `MeshPart` dans Workspace.
4. Sélectionne le `MeshPart` : dans Propriétés, mets **Material = Metal**, **Color = 255, 196, 64** (or), **Reflectance = 0.25**. Mets **Anchored = true**.
5. Renomme-le, puis déplace-le dans **ServerStorage → AspiCustomAssets** :
   - `Objects/OBJ_M11` pour remplacer l'objet mythique « Buste aux dents d'or » (aspirable dans le musée et la chambre forte) : supprime d'abord le modèle natif `OBJ_M11` qui s'y trouve.
   - `Decor/DEC_STATUE` pour en faire la statue du champion dans le hall (sur le socle de droite, face à l'entrée). Sans ce modèle, le jeu construit un buste doré natif.
   Tu peux faire les deux : duplique le `MeshPart` (Ctrl+D) et range une copie dans chaque dossier.
6. Enregistre la place, puis **Play** : le buste apparaît normalisé (3,4 studs comme objet, 6,5 studs comme statue) avec son aura de rareté ou son halo doré.

Le nom est le seul lien avec le jeu : `OBJ_M11` et `DEC_STATUE`, majuscules comprises. Le chargeur ignore les sous-dossiers.

## Réutiliser ce flux pour d'autres modèles Meshy

- Réduis chaque modèle sous 10 000 triangles avant import (décimation dans Meshy, Blender ou `tools/`), sinon l'importeur le refuse ou le découpe.
- Un seul `MeshPart` par objet suffit ; si le modèle est en plusieurs morceaux, regroupe-les dans un `Model` nommé avec l'ID.
- Les textures importées avec le GLB (SurfaceAppearance) sont conservées si tu publies la place depuis ce même compte ; le code ne les modifie pas.
- Les IDs à respecter sont ceux de `src/shared/Catalog.lua` (`OBJ_…`, `ASP_…`, `MOD_…`) et de la table des décors de [MODELES_3D.md](MODELES_3D.md).
- Ne dessine pas de socle, d'aura ni de disque dans le maillage : le jeu les ajoute.
