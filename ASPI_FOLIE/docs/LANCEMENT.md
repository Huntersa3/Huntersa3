# Ce que tu dois faire pour lancer ASPI FOLIE

Version 3.0 - préparation du 26 septembre 2026. Nouveautés : maison de sept pièces (portes par niveau, chambre forte aux chances truquées), 62 objets 3D refaits, sacs améliorables à part, packs qui révèlent un objet en 3D, marché entre joueurs, missions du jour, phrases rapides, tutoriel de départ, aspiration sans délai et à plusieurs objets, défis de 45 s, duels et vol par souffle (voir `RIVALITE.md`).

## 1. Ouvrir et essayer

Décompresse le dossier complet. Dans Roblox Studio, ouvre `ASPI_FOLIE_v4.0.rbxlx`. En édition, la galerie expose les modèles livrés ; **Play** construit la salle réelle. Tu n'as aucun objet 3D à produire. Le buste Meshy du hall est facultatif : voir [IMPORT_MESHY.md](IMPORT_MESHY.md) pour l'importer une fois dans Studio.

Ouvre la fenêtre **Output / Sortie** et lance une partie. La ligne `ASPI_RELEASE_CHECK` doit se terminer avec un rapport dont `passed` vaut `true`. Ce contrôle vérifie la structure et les modèles dans le moteur ; il ne remplace pas le test manuel.

Avance, aspire, vends chez Mado, améliore, puis termine un défi. Avec un second client (Test > Clients and Servers, 2 joueurs), lance un duel depuis le bouton DUEL et souffle sur l'autre joueur pour vérifier le vol et le bouclier. En Studio, le badge SESSION signifie que le test recommence sans sauvegarde à son arrêt. C'est le réglage livré.

## 2. Créer ton expérience Roblox

Utilise **File > Publish to Roblox** et choisis ton compte ou ton groupe propriétaire. Nomme le jeu **ASPI FOLIE**. Laisse d'abord son audience privée. Configure huit joueurs maximum, puis teste PC et téléphone avec les appareils que tu comptes réellement prendre en charge.

Garde une expérience distincte pour les essais de sauvegarde et d'achats. Les DataStores appartiennent à l'expérience : copier la place vers une autre expérience ne transfère pas les profils. Conserve les noms de DataStore dans `Config` lorsque tu mets à jour un jeu existant, afin de préserver sa progression.

Dans une expérience publiée, les profils utilisent automatiquement le mode LIVE. Pour un test Studio persistant, suis `PERSISTENCE.md` : activer les services API dans Studio ne doit se faire que sur l'expérience de développement, avec `STUDIO_PERSISTENCE = true`. Ne change pas le nom du magasin en production pour « réparer » un chargement.

## 3. Installer les sons fournis

Importe les huit WAV de `audio/` dans Roblox, sous le propriétaire du jeu. Donne à l'expérience les droits d'utilisation nécessaires et attends leur validation. Dans l'Explorateur de Studio, ouvre `ReplicatedStorage > AspiShared > Config`, puis complète `AUDIO` avec leurs IDs :

```lua
AUDIO = {
    Enabled = true, Volume = 0.35,
    Capture = "rbxassetid://TON_ID_CAPTURE",
    Sell = "rbxassetid://TON_ID_SELL",
    Upgrade = "rbxassetid://TON_ID_UPGRADE",
    Pack = "rbxassetid://TON_ID_PACK",
    Obtain = "rbxassetid://TON_ID_OBTAIN",
    Blow = "rbxassetid://TON_ID_BLOW",
    Suction = "rbxassetid://TON_ID_SUCTION",
    Ambient = "rbxassetid://TON_ID_AMBIENT",
},
```

Remplace chaque texte `TON_ID_...` par le nombre fourni par Roblox. Les champs vides du fichier livré sont silencieux et ne bloquent pas le jeu. Suction et Ambient sont des boucles ; les autres sons sont ponctuels. Republie la place après configuration. Tu peux régler le volume et couper la musique depuis l'interface.

## 4. Activer les Robux, si tu les veux au lancement

La boucle gratuite est complète. Pour vendre des avantages fixes, crée les **Developer Products** de cette expérience dans le Creator Dashboard. Le fichier `ProductConfig` définit les contenus exacts ; utilise ces mêmes descriptions dans Roblox.

Pour commencer, tu peux activer seulement le produit `level_one` et un produit de pièces. Pour vendre un objet précis, crée un produit par type d'objet et complète la ligne correspondante dans `ItemProducts`, par exemple `OBJ_R08` pour le diamant azur.

Dans `ReplicatedStorage > AspiShared > ProductConfig`, remplace `productId = 0` par le vrai ID et mets `enabled = true` sur les offres retenues. Mets ensuite `ProductConfig.Enabled = true` et `Config.MONETIZATION_ENABLED = true`. Aucun prix Robux n'est figé dans le code : configure le prix côté Roblox, puis vérifie le prix affiché et la fenêtre native sur le compte acheteur.

Un niveau acheté est accordé immédiatement. Si le joueur atteint déjà le niveau 30 avant la livraison d'un achat antérieur, il reçoit les **5 000 pièces** annoncées en compensation. Un objet acheté attend dans **Livraisons**, même si le sac est plein ou si l'objet au sol a expiré.

Teste d'abord dans une expérience de développement publiée. Prévois un compte test et le coût éventuel des transactions de validation. Vérifie le débit, la livraison, la reconnexion, le sac plein et un reçu rejoué par la suite automatisée. Aucun paiement réel n'a été réalisé lors de la préparation du projet.

Garde les ventes hors expérience désactivées pour ce lancement. Un produit déjà vendu doit conserver son ID, son contenu et son entrée historique ; pour le retirer, désactive uniquement son offre. N'ajoute pas un second script `ProcessReceipt`. Lis `COMMERCE.md` avant activation.

## 5. Faire la recette réelle

Exécute `TESTS_STUDIO.md`. Les étapes bloquantes sont :

- Aucun message d'erreur et contrôle structurel réussi dans Studio.
- Un nouveau joueur comprend la collecte en cinq secondes après chargement.
- Deux joueurs visant le même objet ne reçoivent pas deux récompenses.
- Huit joueurs peuvent jouer et lancer leurs défis sans fuite de ressources.
- Le sac, les niveaux, les styles et les livraisons reviennent après reconnexion au serveur publié.
- Les achats testés arrivent une fois, y compris après interruption de connexion.
- Un record qualifié est conservé puis apparaît dans le classement après son délai d'actualisation.
- Sur le téléphone cible : contrôles accessibles, interface lisible et fréquence d'image acceptable.

Objectifs de départ à mesurer : au moins 30 FPS stables sur le téléphone cible, pas de gel pendant une vente ou un paiement, première interaction comprise en cinq secondes. Ce sont des objectifs ; aucune mesure réelle n'est prétendue dans ce dossier.

Si une erreur apparaît, conserve le message complet d'Output et les étapes de reproduction. N'efface pas les profils ou reçus pour contourner l'erreur. Garde l'audience privée tant que les étapes bloquantes ne passent pas.

## 6. Préparer la page du jeu

Importe `art/ASPI_FOLIE_icone_512.png` et `art/ASPI_FOLIE_miniature_1920x1080.png`. Ce sont des compositions des modèles réels, pas des captures de parties Roblox. La modération et l'acceptation des images restent du ressort de Roblox.

Description proposée :

> Aspire le bazar, vends tes trouvailles et transforme ton vieux coucou en aspirateur de compétition ! Découvre 60 objets, collectionne les plus rares et relève des défis de 90 secondes avec le même équipement pour tous. Les objets déjà dans ton sac restent à toi.

N'annonce pas d'échanges entre joueurs, de vol du sac ou de récompense en Robux : ces fonctions ne font pas partie du jeu livré.

## 7. Ouvrir au public

Complète le questionnaire de maturité et de conformité selon le contenu réel. Dans les paramètres de l'expérience, règle l'audience quand la recette est réussie. Pour viser les moins de 16 ans, vérifie également les exigences actuelles Roblox Kids / Select : compte vérifié, protections du compte, conditions d'accès et évaluation du jeu. Ces démarches doivent être effectuées par le propriétaire du compte ; leur validation ne découle pas de la qualité du code.

Les exigences et l'interface de publication évoluent. Vérifie les liens officiels ci-dessous au moment du lancement ; l'audience disponible est celle indiquée par ton Creator Dashboard. La place n'a pas été publiée automatiquement.

## 8. Surveiller après ouverture

Observe les erreurs serveur, les échecs de chargement, les délais de livraison et les performances. Vérifie le parcours d'un nouveau joueur après chaque mise à jour importante. Archive la place et les sources avant une nouvelle publication, et teste les migrations dans l'expérience de développement.

La version 2 des profils reprend les profils antérieurs en ajoutant livraisons et records. Ne reviens pas à l'ancien code après migration : il refuse les versions de profils futures. Un retour arrière de place peut aussi remettre un ancien gestionnaire de reçus ; prépare les correctifs sur la version actuelle.

Le journal des paiements est permanent, borné et protégé : les nouvelles invitations d'achat se ferment avant 18 000 reçus enregistrés sur un profil. Une migration d'exploitation doit être prévue avant cette limite. Ne supprime jamais les reçus pour libérer de la place, sous peine de livrer deux fois de vieux achats.

## Sources officielles vérifiées

- Publication : https://create.roblox.com/docs/production/publishing/publish-games-and-places
- Publics jeunes : https://create.roblox.com/docs/production/publishing/kids-and-select
- Produits et reçus : https://create.roblox.com/docs/production/monetization/developer-products
- MarketplaceService : https://create.roblox.com/docs/reference/engine/classes/MarketplaceService
- Audio et droits d'usage : https://create.roblox.com/docs/audio/assets
- Sauvegardes : https://create.roblox.com/docs/cloud-services/data-stores
- Budgets : https://create.roblox.com/docs/cloud-services/data-stores/error-codes-and-limits
