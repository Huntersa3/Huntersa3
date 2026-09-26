# Rivalité : duels 1 contre 1 et vol par souffle

Version 3.0. Plusieurs façons de se mesurer aux autres joueurs, toutes deux arbitrées par le serveur.

## Duel 1 contre 1

- Ouvre **DUEL** (bouton latéral ou touche V), choisis un joueur du serveur et appuie sur **DÉFIER**. L'autre joueur voit une carte d'invitation pendant 25 secondes et accepte ou refuse.
- Le duel dure **45 secondes** (`DUEL_SECONDS` dans `Config.lua`). Chacun garde son propre aspirateur et aspire les objets normaux de la salle. La **valeur** de tout ce qui est aspiré compte.
- Le gagnant remporte **1 trophée** et un bonus de pièces (25 + 25 % des deux scores). Le perdant garde tout ce qu'il a aspiré et ne perd rien. Égalité : personne ne gagne de trophée.
- Quitter le serveur pendant un duel donne la victoire à l'adversaire.
- Les trophées sont sauvegardés dans le profil (`trophies`, `duelsPlayed`, `duelsWon`) et projetés dans un classement mondial séparé (`DUEL_RANKINGS_DATASTORE_NAME`). Ils apparaissent aussi dans les leaderstats Roblox (colonne « Trophées »).
- Un joueur en défi 90 s, en duel, ou dont le profil n'est pas chargé ne peut ni défier ni être défié. Après un duel, 10 s de pause (`DUEL_COOLDOWN`).

## Vol par souffle

- Souffler (F ou bouton **SOUFFLER**) en direction d'un joueur proche (portée du souffle + 2,5 studs, cône de 70°) fait tomber **3 objets** de son sac (`STEAL_COUNT`). Ils réapparaissent au sol autour de lui comme du butin libre pendant 40 s (`STEAL_LOOT_SECONDS`) : n'importe qui peut les ramasser, y compris la victime.
- La victime reçoit un **bouclier de 12 s** (`STEAL_SHIELD_SECONDS`) pendant lequel personne ne peut la voler. Un seul joueur est touché par souffle.
- Les objets achetés en Robux (livraisons payées) **ne tombent jamais**. Le vol est impossible près de Mado, pendant un défi 90 s, ou si l'un des deux joueurs est en **mode paisible**.
- **Mode paisible** : dans RÉGLAGES, chaque joueur peut désactiver la rivalité pour lui-même. Il ne peut alors ni voler ni être volé. Le choix est sauvegardé dans le profil (`peaceful`). Pour désactiver le vol sur tout le serveur : `STEAL_ENABLED = false` dans `Config.lua`.

## Marché entre joueurs (version 3.0)

- Bouton **MARCHÉ** (touche M) : onglet *Vendre* pour mettre un objet de son sac en vente à un prix en pièces (le prix proposé part de 1,5 × la valeur Mado, ajustable avec − / +), onglet *Acheter* pour acheter les objets des autres joueurs du serveur, onglet *Mes ventes* pour reprendre une annonce.
- L'objet quitte le sac le temps de la vente (dépôt serveur). Six annonces maximum par joueur. Si le vendeur quitte le serveur, ses annonces lui reviennent dans le sac. Les objets achetés en Robux ne se revendent pas. Le module `Market.lua` fait passer chaque mouvement de pièces et d'objet par `Core` dans `ProfileStore:Update` : le marché ne crée jamais de valeur.

## Tableaux dans la salle

Trois panneaux muraux au sud de la salle, face à l'apparition : **Top ventes du serveur**, **Top duels du monde** (trophées) et **Records défi 90 s du monde**. Ils sont rafraîchis toutes les 5 secondes par le serveur.

## Ce que les tests couvrent

`tests/runtime_smoke_spec.lua` rejoue avec le vrai `Main.server.lua` : un souffle qui fait tomber trois objets, le bouclier, le mode paisible, une invitation de duel, l'acceptation, la comptabilisation d'une capture, la fin du duel avec attribution d'un trophée et sa projection dans le classement. `tests/core_spec.lua` couvre `dropFromBag`, `duelResult` et `setPeaceful`. Le comportement réseau réel, les distances physiques et le ressenti à plusieurs restent à vérifier dans Roblox Studio (voir `docs/TESTS_STUDIO.md`).
