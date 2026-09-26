# ASPI FOLIE - version 4.0, dossier de lancement

Le jeu, ses modèles 3D et ses sources sont inclus. Ouvre **ASPI_FOLIE_v4.0.rbxlx** dans Roblox Studio, puis lance **Play**. La galerie de modèles visible en édition laisse place à la maison de jeu au démarrage.

**Ce qui reste à faire de ton côté :** publier sur ton compte, importer les huit sons, importer le buste Meshy (voir [docs/IMPORT_MESHY.md](docs/IMPORT_MESHY.md)), renseigner tes identifiants de produits si tu actives les Robux, puis exécuter la recette réelle et ouvrir le jeu au public. Le guide **GUIDE_LANCEMENT.pdf** et [docs/LANCEMENT.md](docs/LANCEMENT.md) donnent l'ordre exact.

Le code a été vérifié hors moteur (tests automatisés, dont l'exécution réelle de la construction de la maison et des auras sous un adaptateur moteur). Le projet n'a pas été exécuté dans Roblox Studio ici : le premier Play chez toi reste l'étape clé (voir [docs/TESTS_STUDIO.md](docs/TESTS_STUDIO.md)).

## Nouveautés de la version 4.0 : nouvelle direction artistique

- **Des vraies pièces, plus de plaques.** Chaque salle est un intérieur meublé : sol en carrelage, parquet, marbre, béton ou ardoise ; murs en plâtre avec plinthes, lambris, corniches et cadres ; plafond avec verrière centrale et lampes suspendues ; fenêtres sur les murs extérieurs. Les objets à aspirer sont posés **directement au sol**, dispersés entre les meubles (30 emplacements par pièce, 20 dans la chambre forte, calculés hors des empreintes du mobilier).
  - **Cuisine** : plan de travail, évier, cuisinière et hotte, frigo, placards hauts, table ronde avec chaises, horloge.
  - **Salle de jeux** : grand tapis rond, télé et console, poufs, coffre à jouets, étagère, panier de basket.
  - **Atelier** : établis, panneaux à outils, servante rouge, bidons, étagère métallique, échelle, engrenages muraux, bande de sécurité.
  - **Salon** : cheminée allumée, canapé, table basse en verre, fauteuil, bibliothèque, lampadaire, plantes, tapis.
  - **Musée des trésors** : marbre damier, tapis rouge jusqu'au coffre, colonnes, vitrines sur socles, cordons de velours, lustre, cadres dorés.
  - **Observatoire** : sol ardoise avec carte du ciel en néon, télescope, planètes suspendues, pupitre à écrans, globe.
  - **Chambre forte** : murs d'acier, porte blindée, lingots et piles de pièces, colonnes, lasers rouges.
- **Hall des champions.** Au sud de la maison, une grande salle de pierre orange et prune avec colonnes, lustre et appliques : les trois classements (ventes du serveur, duels et records du monde) sont des tableaux muraux à 8 lignes avec médaille, **photo de l'avatar**, nom et score ; la **statue d'or du champion** (le buste Meshy importé, ou un buste doré natif) porte le nom du meilleur vendeur ; le trophée du Grand Bazar et le comptoir de Mado (enseigne néon, étagère de pièces détachées) complètent le hall.
- **Auras de joueur animées.** Chaque châssis d'aspirateur donne une aura visible par tous, animée à chaque image : disque et runes au sol (dès *Turbo Biscotte*), anneaux de runes flottants (dès *Bazar 300*), orbes en orbite et étincelles (*Coffre-Turbo*), colonnes de lumière et traînées (*Comète Express*), éclairs, onde de choc et six orbes pour le *Grand Dévore-bazar*. La couleur d'accent suit le look équipé. Une annonce « AURA … » s'affiche quand un nouveau châssis est atteint. Le réglage *Effets réduits* ne garde que l'anneau et la lumière.
- **Auras de rareté refaites.** Un objet commun n'a rien sous lui. Inhabituel : anneau néon et lumière. Rare : runes tournantes. Épique : colonne de lumière et étiquette. Légendaire : orbes en orbite et étincelles. Mythique : halo incliné en plus.
- **62 objets restylés.** Les visages dessinés (yeux, sourires, joues) ont été retirés, les couleurs sont plus profondes, l'or et l'acier utilisent le matériau Metal, les cristaux le matériau Glass. La géométrie et les identifiants sont inchangés.
- **Buste Meshy.** Le fichier GLB fourni a été réduit à 9 000 triangles et préparé pour l'importeur Studio (`art/imports/`). Une fois importé et rangé sous `OBJ_M11` ou `DEC_STATUE`, le jeu l'utilise automatiquement.
- **Lumière.** Soleil de milieu d'après-midi par les verrières, ambiance plus chaude, bloom sur les néons, rayons de soleil, atmosphère légère.
- Conservé de la 3.0 : maison de sept pièces avec chances truquées dans la chambre forte, sac indépendant, aspiration sans délai, packs 3D, marché, missions du jour, phrases rapides, tutoriel, album, boutique, duels et vol par souffle.

## Jeu en cinq secondes

Marche sur les objets : ton aspirateur les avale. Suis la flèche jusqu'à **Mado** (hall au sud) pour vendre. Avec les pièces, améliore l'aspi (nouvelles pièces, nouvelles auras) et le sac (moins d'allers-retours). Défie tes amis, vends au marché, termine les missions, et garde un œil sur ton sac : un souffle adverse peut le faire tomber.

## Commandes

| Action | Commande |
|---|---|
| Se déplacer | Commandes Roblox habituelles / joystick tactile |
| Caméra | Clic droit ou glisser / molette pour zoomer ; pince sur téléphone |
| Aspirer | Automatique et sans délai ; bouton ASPI pour mettre en pause |
| Atelier (vendre, aspi, sac, modules) | Bouton ATELIER ou E près de Mado |
| Souffler | F ou bouton tactile ; fait tomber le sac d'un joueur visé |
| Album / Marché / Duel / Parler | C / M / V / T ou boutons |
| Fermer un panneau | Croix rouge ou B |
| Missions, packs, défi, boutique, réglages | Boutons de l'interface |

## Organisation

| Emplacement | Contenu |
|---|---|
| ASPI_FOLIE_v4.0.rbxlx | Place autonome à ouvrir dans Studio |
| ASPI_FOLIE_Modeles_3D.rbxmx | Bibliothèque native des 89 modèles restylés, déjà intégrée à la place |
| src/ | Dix-sept scripts (dont `World.lua` réécrit et le module client `Auras.lua`) |
| assets3d/models.json | Géométrie de toutes les pièces (`generate_models.py` → `stylize_models.py` → `restyle_models.py`) |
| art/ | Aperçus de la maison (`ASPI_FOLIE_maison_*.png`), planches des objets, miniature, icône, GLB, `imports/` (buste Meshy prêt pour Studio) |
| audio/ | Huit WAV originaux et manifeste |
| docs/ | Publication, commerce, rivalité et marché, sauvegardes, modèles, import Meshy, tests |
| tests/ | Scénarios automatisés hors Roblox, dont `world_spec.lua` et `auras_spec.lua` sur le vrai code |
| tools/ | Génération des modèles, restylage, export et rendu de la maison, audio, GLB, place |

`python3 tools/run_checks.py` rejoue tous les tests et reconstruit la place (Lua 5.4 ou texlua requis). `lua5.4 tools/export_room.lua` puis `python3 tools/render_room.py` régénèrent les aperçus de la maison. Reconstruire remplace le fichier généré et ne récupère pas les modifications faites uniquement dans Studio.

## Réglages rapides (ReplicatedStorage > AspiShared > Config)

| Clé | Rôle | Valeur livrée |
|---|---|---|
| `CAPTURE_INSTANT_RATIO` / `CAPTURE_SLOT_POWER` / `CAPTURE_MAX_SLOTS` | Aspiration instantanée / puissance par emplacement / emplacements max | 2.2 / 45 / 4 |
| `VAULT_MIN_LEVEL` | Niveau qui ouvre la chambre forte sans Pass | 28 |
| `CONTRACT_SECONDS` / `DUEL_SECONDS` | Durée du défi / du duel | 45 / 45 |
| `STEAL_ENABLED` / `STEAL_COUNT` / `STEAL_SHIELD_SECONDS` | Vol par souffle | true / 3 / 12 |
| `LOOT_SCALE` / `MAX_LOOT` / `SPAWN_INTERVAL` | Taille et quantité d'objets | 1.7 / 170 / 0.22 |
| `QUICK_CHAT` | Les dix phrases rapides | liste modifiable |

Les styles d'aura (couleurs, nombre d'anneaux, d'orbes, de colonnes, particules) se règlent dans `src/client/Auras.lua` (table `STYLES`, une ligne par châssis). Le mobilier et les couleurs des pièces se règlent dans `src/server/World.lua` (fonctions `rooms.GOU` … `rooms.VAU`, `buildHall`). Les probabilités par rareté et les prix des sacs se règlent dans `design/balance.json` puis `python3 tools/generate_catalog.py`.

## Périmètre de cette version

Les échanges d'objet contre objet et les enchères ne font pas partie des règles livrées (le marché est à prix fixe). L'équilibre à long terme, la stabilité réseau et les performances (auras et mobilier sur téléphone) doivent être observés pendant les essais puis au lancement. Le rapport [docs/VERIFICATION.md](docs/VERIFICATION.md) distingue les contrôles exécutés des validations restant à faire.
