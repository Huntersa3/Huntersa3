# Recette dans Roblox Studio

Ces essais restent à exécuter dans le moteur. Ne pas confondre une simulation réussie avec une validation Roblox réelle.

## Essai individuel

1. Ouvrir la place, lancer Play : aucune erreur rouge dans Output, salle visible, avatar et aspirateur présents.
2. Mesurer le temps entre l'apparition et la première capture sans consigne orale. Cible : moins de 5 secondes après chargement. Le joueur doit pouvoir dire « je ramasse, je vends, j'améliore ».
3. Capturer les trois objets proches : sac et valeur augmentent, album enregistre la découverte. Tourner le dos ou s'éloigner interrompt la capture après une courte tolérance.
4. Chercher un objet au-dessus de son niveau : message de niveau requis ; aucune collecte automatique ; une offre fixe éventuelle demande une action explicite.
5. Remplir le sac : aucune collecte au-delà de la capacité. Rejoindre Mado, vendre ; bonus de première vente une seule fois, album conservé.
6. Acheter un niveau ; vérifier coût, monnaie restante, niveau, taille de sac et apparence. Un manque de pièces ne doit rien modifier.
7. Acheter et équiper un module disponible ; comparer ses statistiques et la description. Une cuve plus petite est refusée si le sac ne tient plus dedans.
8. Ouvrir le pack offert : un cosmétique apparaît. Équiper ; fabriquer si assez de fils. Les packs gagnés sont gratuits.
9. Démarrer un défi avec un sac personnel non vide : niveau de prêt, objets temporaires, dépôt, compte à rebours de 90 secondes. À la fin, retrouver exactement son sac personnel et son équipement.
10. Rester immobile pendant un défi : pas de récompense. Jouer assez longtemps pour satisfaire les deux conditions : récompense une fois. Trois bons deviennent un pack.
11. Réinitialiser le personnage au milieu d'un défi : pas de récompense partielle, pas de piste bloquée ni de sac perdu.
12. Attendre la pluie de popcorn : message, apparition des objets dans le secteur goûter, retour au cycle normal.

## Deux clients puis huit

Utiliser le mode de test serveur et plusieurs clients de Studio.

1. Approcher simultanément le même objet : un seul joueur reçoit l'objet. L'autre ne doit recevoir ni pièces ni entrée de sac.
2. Vérifier que les objets personnels de l'introduction ne se ramassent pas par un autre joueur.
3. Un joueur vend, l'autre reste dans la salle : classement actualisé, aucun changement du sac de l'autre.
4. Plusieurs joueurs lancent un défi : pistes distinctes, cuves et scores isolés, pas de capture dans la piste d'autrui.
5. Quitter pendant une capture rare, une vente et une récompense ; revenir et inspecter les données sauvegardées avec le mode adapté.
6. Tester huit joueurs et une salle remplie ; observer FPS, durée des mises à jour serveur et nombre d'instances pendant 15 minutes.

## Maison, sacs, packs, marché, missions (version 3.0)

Au premier Play : l'écran de bienvenue en quatre cartes doit apparaître (Suivant / C'est parti). Aspirer trois objets fait apparaître la flèche dorée au-dessus de la tête qui pointe vers Mado ; elle disparaît chez Mado. Les portes des pièces au-dessus du niveau bloquent le personnage et affichent « Niveau N » ; après amélioration, la porte devient translucide et « Ouvert ». Chez Mado, l'onglet *Sac* agrandit le sac sans changer le niveau de l'aspi (le sac 3D dans le dos grossit). Ouvrir un pack (première vente) montre l'objet 3D en rotation dans une fenêtre avec le son Obtain ; l'objet est dans BOUTIQUE ▸ Livraisons. Dans l'album, les objets non trouvés sont noirs avec un « ? ». Avec deux clients : mettre un objet en vente au MARCHÉ, l'acheter depuis l'autre client, vérifier pièces et sacs des deux côtés, puis reprendre une annonce. MISSIONS : trois missions, la barre progresse, RÉCUPÉRER paie une fois. PARLER : la phrase s'affiche au-dessus de la tête des deux côtés. Un aspi 2,2 × plus fort que l'objet l'aspire instantanément, et plusieurs objets partent en même temps dès 45 de puissance. La chambre forte (derrière le Musée) reste fermée sous le niveau 28 sans Pass ; avec `vaultPass` forcé dans le profil de test, la porte s'ouvre et les objets rares se laissent aspirer quel que soit le niveau.

## Rivalité (version 2.0)

Avec deux clients : le joueur A ouvre DUEL, défie B ; B voit la carte d'invitation et accepte. Vérifier que les deux HUD affichent le compte à rebours de 60 s et les scores, que chaque capture fait monter le score de son auteur, et qu'à la fin le gagnant reçoit l'écran VICTOIRE, +1 trophée dans la colonne « Trophées » des leaderstats et dans le panneau mural TOP DUELS. Quitter le serveur pendant un duel doit donner la victoire à l'autre.

Toujours avec deux clients, hors de l'atelier : A remplit son sac, B se place face à A à moins de 7 studs et souffle (F). Trois objets tombent au sol autour de A, A voit le flash rouge et le bouclier de 12 s dans sa carte d'état, un second souffle pendant le bouclier ne fait rien. Activer le mode paisible dans RÉGLAGES sur l'un des deux doit empêcher tout vol. Les objets achetés en Robux ne doivent jamais tomber.

## Sauvegardes

1. En mode SESSION, arrêt puis Play : profil remis à zéro, badge explicite.
2. En mode DEVELOPMENT configuré, collecter, vendre, améliorer, quitter puis revenir : progression restaurée.
3. Tester une coupure réseau/service dans l'environnement de développement ; le jeu doit refuser l'opération incertaine et ne pas remettre le profil à zéro.
4. Vérifier la reconnexion rapide après départ, l'arrêt du serveur et une connexion concurrente au même profil.
5. Répéter sur un serveur publié privé avant ouverture au public. Ne pas activer les API Studio sur le DataStore de production pour les essais.

## Écrans et accessibilité

- Émulateur téléphone en portrait et paysage : boutons lisibles, sac visible, joystick dégagé, panneaux défilants accessibles.
- Petit écran PC : fermeture des panneaux possible, aucune action indispensable hors écran.
- Vérifier les six raretés avec leurs noms, pas seulement leurs couleurs.
- À deux personnes : faire jouer un nouvel utilisateur sans expliquer les contrôles et observer les blocages.

## Automatisation disponible

Depuis la racine du projet :

```sh
texlua tests/syntax_spec.lua
texlua tests/core_spec.lua
texlua tests/profile_spec.lua
texlua tests/contract_spec.lua
texlua tests/commerce_spec.lua
texlua tests/rankings_spec.lua
texlua tests/runtime_smoke_spec.lua
python3 tools/build_place.py
```

Les tests Lua utilisent la partie commune à Lua et Luau ; les fichiers source n'emploient pas d'annotations Luau. `texlua` vient de TeX Live. Un interpréteur Lua compatible peut servir d'alternative pour ces tests. Le constructeur Python vérifie aussi que les sources incluses dans le XML sont identiques aux fichiers de départ.

## Références techniques

- Roblox, limites client/serveur : https://create.roblox.com/docs/scripting/security/client-server-boundary
- Roblox, DataStore : https://create.roblox.com/docs/cloud-services/data-stores
- Roblox, UpdateAsync : https://create.roblox.com/docs/reference/engine/classes/GlobalDataStore
- Roblox, caméra : https://create.roblox.com/docs/workspace/camera
- Roblox, ProximityPrompt : https://create.roblox.com/docs/reference/engine/classes/ProximityPrompt

## Achats et records (inchangés depuis la version 1.0)

- Activer des produits de test dans une expérience publiée séparée ; vérifier le prix personnalisé, la confirmation Roblox et la livraison après sauvegarde.
- Acheter un objet avec un niveau trop bas et un sac plein : livraison conservée, retrait refusé sans perte, retrait possible après vente.
- Acheter un niveau pendant un défi : l’aspirateur de prêt garde ses statistiques, le niveau personnel est appliqué au retour.
- Fermer une invitation d’achat sans payer : aucun avantage. Désactiver une offre conserve la capacité à traiter son reçu historique.
- Reconnecter après un paiement interrompu ; vérifier le reçu sauvegardé et l’absence de double attribution.
- Terminer un contrat qualifié : record sauvegardé ; le classement mondial se met à jour de façon différée. Une panne du classement ne retire pas le record personnel.
- Courir pendant une sauvegarde lente et simuler une latence mobile : pas de correction de position abusive. Tester les téléportations impossibles dans l’environnement de développement.
- Ouvrir/fermer l’album et la boutique plusieurs fois : au plus12 aperçus simultanés, pas d’accumulation de sons ou d’instances de prévisualisation.


## Contrôles propres à la version 4.0

1. **Maison** : à l'apparition dans la cuisine, vérifier que le sol est carrelé, que les meubles (plan de travail, frigo, table) bloquent le passage, que les objets sont posés au sol sans plaque et qu'aucun objet n'apparaît dans un meuble. Traverser les sept pièces et le hall : chaque porte affiche sa plaque de nom et son cadenas, les plafonds sont fermés et la caméra ne sort pas de la pièce.
2. **Lumière** : le soleil traverse les verrières ; les zones hors verrière restent lisibles grâce aux lampes ; les néons (auras, enseigne Mado, lasers du coffre) brillent avec le bloom. Sur téléphone, passer la qualité graphique au minimum et vérifier la lisibilité.
3. **Auras** : équiper chaque châssis (ou modifier `level` d'un profil Studio) et vérifier l'aura correspondante sur son propre avatar et sur un second joueur (test *Local Server* à deux). L'annonce « AURA … » apparaît au changement de châssis. Activer *Effets réduits* : seuls l'anneau et la lumière restent. L'aura disparaît à la mort du personnage et revient à la réapparition.
4. **Objets** : les raretés Inhabituel à Mythique affichent anneau, runes, colonne, orbes et halo selon le palier ; la capture reste inchangée (progression, sac, vente).
5. **Hall des champions** : les trois tableaux affichent des lignes avec vignette d'avatar après une vente, un duel gagné et un défi terminé ; la plaque de la statue porte le nom du meilleur vendeur du serveur ; Mado, l'invite E et le comptoir fonctionnent comme avant.
6. **Statue importée** : après l'import décrit dans [IMPORT_MESHY.md](IMPORT_MESHY.md), le buste remplace le buste natif sur le socle et, si rangé sous `OBJ_M11`, apparaît comme objet mythique aspirable.
7. **Performance** : salle pleine (170 objets) avec huit joueurs et auras maximales : surveiller le nombre d'images par seconde sur l'appareil cible ; réduire `STYLES` dans `Auras.lua` (orbes, colonnes, particules) si nécessaire.
