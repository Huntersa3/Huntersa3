# Boutique Roblox et livraisons

Les achats sont codés, mais **désactivés tant que les vrais produits de ton
expérience n'ont pas été configurés et testés sur Roblox**. Les tests livrés sont
des simulations déterministes de l'API ; aucun paiement réel n'a été effectué.

## Contenus fixes

| Type | Livraison après reçu enregistré |
|---|---|
| `level` | +1 niveau immédiatement, sans marchand. Si le niveau 30 est déjà atteint lors du traitement, compensation fixe de 5 000 pièces. |
| `coins` | Montant fixe ajouté au solde : trois exemples de 500, 2 500 et 10 000 pièces. Les améliorations en pièces restent chez Mado. |
| `item` | Un exemplaire exact du type d'objet annoncé, placé dans les livraisons permanentes. |
| `cosmetic` | Le style précis annoncé ; s'il est déjà possédé lors de la livraison, compensation fixe en fils indiquée dans le produit. |

Les produits n'achètent ni un tirage, ni une probabilité, ni un pack aléatoire.
Un objet acheté reste disponible dans les livraisons si l'objet aperçu dans la
pièce disparaît, si un autre joueur le ramasse ou si le joueur se déconnecte.
L'achat porte sur **un exemplaire du type annoncé**, pas sur une réservation de
l'instance visible. Le niveau minimal n'est pas requis au retrait ; la cuve doit
avoir assez de place. Sinon, la livraison demeure intacte. L'album se débloque
au retrait. Une vente composée uniquement d'objets payés ne déclenche pas le pack
de première vente ; celui-ci exige un objet collecté en exploration.

## Configuration

1. Publie une expérience de test distincte. Crée les Developer Products dans son
   Creator Dashboard, avec des noms et descriptions reprenant exactement les
   promesses ci-dessus. Les pass et IDs de modèles ne sont pas des Product IDs.
2. Dans `src/shared/ProductConfig.lua`, remplace les `productId = 0` des produits
   souhaités par leurs véritables IDs. Active leur champ `enabled`.
3. Les 60 objets ont chacun une entrée directement modifiable dans `ItemProducts`.
   Exemple : `OBJ_R08 = {productId = 123456789, enabled = true}`. Le nombre montré
   est un exemple de forme, pas un ID utilisable.
4. Passe `ProductConfig.Enabled` et `Config.MONETIZATION_ENABLED` à `true`.
   Un ID zéro reste exclu de la boutique et des prompts, même si les flags sont
   activés. Les doublons de Product ID et produits incohérents sont refusés.
5. Conserve la vente externe des Developer Products désactivée dans les réglages
   Roblox pour cette version : les promesses, limites et explications sont
   présentées dans l'interface du jeu. Le traitement accepte néanmoins un reçu
   externe valide pour un produit connu afin de ne jamais ignorer un paiement.
6. Teste sur l'expérience publiée avec son stockage séparé, des produits de faible
   montant et les comptes de test prévus. Ne teste pas de vrais achats contre le
   datastore de production de tes joueurs.

Les modes Studio `SESSION` et `DEVELOPMENT` refusent de confirmer des paiements
réels : une livraison reconnue doit être enregistrée en mode `LIVE`. Les tests
locaux utilisent des services injectés, sans ouvrir de fenêtre de paiement.

**Ne modifie jamais la promesse d'un ID déjà vendu.** Pour retirer un produit,
passe uniquement `enabled = false` et garde son mapping historique. Pour changer
le montant, l'objet, le style ou la compensation, crée un **nouveau** produit et
une nouvelle entrée. Les reçus tardifs utilisent le mapping historique, même si
la boutique entière est désactivée.

## Prix et confirmation

Le serveur récupère les informations du produit avec
`GetProductInfoAsync(productId, Enum.InfoType.Product)` et valide notamment la
mise en vente et un prix numérique positif avant d'ouvrir le prompt. Il n'accepte
du client qu'un SKU connu, jamais un prix, une récompense ou un Product ID libre.
Il limite la fréquence et garde une seule fenêtre d'achat active par joueur.

Le prix éventuellement transmis par le serveur est une estimation. L'interface
récupère le prix pour le joueur depuis son LocalScript afin de prendre en compte
la tarification régionale/personnalisée. Le prix final de la fenêtre officielle
Roblox fait autorité. Le contenu livré reste fixe, quel que soit ce prix.

## Traitement d'un paiement

`Commerce:Bind()` installe **une seule** fonction `MarketplaceService.ProcessReceipt`.
Le jeu ne doit pas installer un second gestionnaire ailleurs. L'événement
`PromptProductPurchaseFinished` sert uniquement à libérer le verrou de la fenêtre ;
il ne prouve pas le paiement et ne donne jamais de récompense.

Pour un reçu connu, le serveur attend brièvement le profil chargé. Il enregistre
dans **la même transaction de profil durable** le contenu livré et la clé
`purchase:<PurchaseId>`. Il renvoie `PurchaseGranted` seulement si cette écriture
réussit, ou si une clé déjà enregistrée démontre que ce reçu a déjà été livré.
Un replay ne livre rien de plus. La fonction de mutation ne fait aucun appel
réseau et n'effectue aucun tirage.

En cas d'absence du joueur, profil indisponible, reçu inconnu, plafond empêchant
la livraison ou échec de sauvegarde, le serveur renvoie `NotProcessedYet`. Roblox
peut représenter les reçus non résolus lors d'une connexion ou d'un autre achat ;
**il n'existe pas de délai automatique garanti de nouvelle tentative**. Il ne faut
donc pas annoncer une livraison dans un nombre précis de secondes. Une nouvelle
connexion peut être nécessaire. Un incident ambigu conserve le profil local et
exige de recharger la sauvegarde, conformément à `PERSISTENCE.md`.

L'état du monde n'est jamais une condition de traitement d'un reçu. Les effets,
interfaces ou changements d'apparence déclenchés après la transaction ne peuvent
pas annuler la livraison sauvegardée.

## Historique et limites d'exploitation

Les reçus de paiement ne sont **jamais supprimés**. Les reçus de contrat ont un
préfixe différent et leur nettoyage ne touche pas les achats. La limite du profil
est de 20 000 reçus au total ; les nouveaux prompts sont bloqués dès 18 000 pour
réserver une marge aux reçus déjà payés. Cette limite n'est pas une architecture
de paiements à croissance illimitée : une migration contrôlée du registre est
nécessaire **avant** ce seuil pour les comptes exceptionnellement actifs.

Au plafond dur, les nouveaux reçus restent non résolus, sans suppression d'une
ancienne preuve et sans confirmation trompeuse. Les reçus déjà prouvés continuent
d'être reconnus. Surveille ces seuils en exploitation. Ne relève pas simplement
le plafond sans vérifier la taille JSON maximale du profil et les limites Roblox.

Les soldes conservent les plafonds de l'économie. L'interface refuse un achat
prévisible qui les dépasserait. Si un paiement retardé arrive après un changement
de solde qui empêche sa livraison, le reçu reste en attente : le joueur doit
dépenser la ressource concernée, puis se reconnecter. Il ne perd pas la preuve de
l'achat et aucune confirmation de livraison n'est envoyée prématurément.

## API interne

```lua
local commerce = Commerce.new(Catalog, Config, ProductConfig, store, core, {
    feedback = feedback,
    state = sendState, -- rafraîchir aussi l'aspirateur après un niveau payé
})
commerce:Bind()
task.spawn(function() commerce:RefreshOffers() end)
-- State : data.commerce = commerce:Snapshot(player)
-- RequestPurchase {id = skuId} : commerce:Prompt(player, skuId)
-- ClaimDelivery {id = itemId} : commerce:Claim(player, itemId)
-- PlayerRemoving : commerce:Remove(player)
```

`Snapshot` ne cède pas l'exécution. `Prompt`, `Claim` et `ProcessReceipt` peuvent
attendre une réponse Roblox ou une sauvegarde ; les lancer hors boucle physique.
Les retraits restent disponibles quand la boutique est fermée. La livraison du
type d'objet reste due même si la configuration désactive ensuite son achat.

## Recette avant ouverture réelle

- Achat validé : fermeture de la fenêtre, contenu reçu, puis reconnexion.
- Annulation et fenêtre en erreur : aucune récompense locale.
- Déconnexion avant réponse du paiement, puis reconnexion.
- Représentation du même reçu : une seule attribution.
- Objet devenu absent de la pièce et cuve pleine : livraison conservée.
- Passage au niveau 30 pendant le paiement : compensation affichée de 5 000.
- Prix régional/personnalisé : interface et confirmation Roblox cohérentes.
- Produit retiré de la boutique : son ancien reçu reste traité.
- API DataStore indisponible : aucune confirmation de livraison prématurée.

Documentation officielle consultée pour cette implémentation :

- https://create.roblox.com/docs/production/monetization/developer-products
- https://create.roblox.com/docs/reference/engine/classes/MarketplaceService
- https://create.roblox.com/docs/cloud-services/data-stores/player-data-purchasing

Les validations hors Roblox n'attestent ni du règlement réel d'un paiement, ni
d'une publication prête à recevoir des joueurs sans cette recette.
