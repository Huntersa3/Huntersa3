# Vérification ASPI FOLIE 1.0

Exécution du 25 septembre 2026.

## Contrôles réalisés

| Suite | Résultat | Nature |
|---|---:|---|
| Syntaxe | 14 sources |Analyse Lua, pas moteur Roblox |
| Économie | 27 scénarios réussis |Règles réelles Core |
| Profils | 31 scénarios réussis |Sauvegarde avec backend simulé |
| Commerce | 34 scénarios réussis |Reçus, idempotence, livraison, panne ambiguë |
| Défis | 27 1vérifications réussies |Score, isolation,45 secondes, récompenses |
| Classements | 49 vérifications réussies |Budgets, reprises, record monotone |
| Serveur intégré | 87 vérifications réussies |Véritable Main/services, adaptateurs de moteur |

La simulation intégrée parcourt l’arrivée, la collecte, la vente, l’amélioration, un contrat complet, le record, la déconnexion et l’arrêt. Elle vérifie aussi les régressions de validation du déplacement et les demandes distantes inconnues.

Les 87 modèles utilisent 1268 pièces natives. Les 87 GLB individuels ont été validés : buffers, indices, coordonnées, normales et triangles non dégénérés. Les planches ont été inspectées et les étoiles/diamants corrigés. Le rendu de salle reprend 357 pièces visibles du véritable World.Build par simulation mathématique. Les sept WAV sont des PCM mono 44,1kHz sans écrêtage. Le guide PDF de 13 pages a été rendu et inspecté.

La place XML a été relue ; toutes ses références de modèles existent et les 14 scripts embarqués correspondent exactement aux sources.

## Ce qui n’a pas été validé ici

Roblox Studio n’a pas été exécuté. La physique, les contrôles tactiles réels, les FPS, les connexions Roblox/DataStore, les paiements réels et la compréhension en cinq secondes restent à tester. Les documents TESTS_STUDIO.md et LANCEMENT.md définissent cette recette. Aucune publication ni approbation Roblox n’est prétendue.

Les cibles de performance du brief sont des objectifs, pas des mesures. Le paiement reste désactivé tant que le propriétaire n’a pas configuré ses produits et achevé ses essais.

## Reproduire

`python tools/run_checks.py` exécute les suites puis reconstruit la place. Voir RECONSTRUIRE.md pour les dépendances et les rendus.

## Journal

```text
PASS: 14 source scripts parse; engine execution remains a Studio gate
PASS catalog counts and stable rarity definitions
PASS new profiles are independent and initially empty
PASS catalog price is authoritative and duplicate instance is refused
PASS invalid IDs and low levels cannot collect
PASS full bag refuses atomically without album unlock
PASS first sale pays once, grants one pack, retains album
PASS currency overflow preserves bag and reward eligibility
PASS forged bag values are rejected before economic mutation
PASS upgrades use target-level price and enforce maximum
PASS nonfinite and fractional canonical balances fail closed
PASS modules require level, balance and ownership; only one is active
PASS switching to a smaller tank never deletes inventory
PASS packs cannot be opened without earned packs
PASS base random selection reaches each catalog rarity
PASS tenth below-rare draw uses conditional Rare+ weights
PASS two hundredth missed Mythic is guaranteed, priority over Rare
PASS duplicate cosmetics grant threads but never coins or power
PASS RNG errors and boundary values preserve pack and pity
PASS thread overflow cannot consume a duplicate pack
PASS crafting is deterministic, paid in threads, and cannot repeat
PASS snapshots never expose mutable profile references or receipts
PASS migration rejects future versions and invalid input
PASS migration sanitises nonfinite fields and canonicalises item values
PASS migration preserves full bag despite capacity decrease
PASS migration rejects oversized or sparse inventory without silent truncation
PASS collection replay backstop is bounded and survives migration
PASS migration round-trip is deterministic and preserves all canonical data

27 economy tests passed (plain Lua; Roblox Studio execution not covered).
PASS Studio defaults to explicit memory-only SESSION
PASS development persistence refuses production store name
PASS development persistence uses explicit DEVELOPMENT mode
PASS new LIVE profile is leased before returning
PASS legacy profile migrates without resetting progress
PASS bad migration never overwrites stored profile
PASS read failures never create a fallback profile
PASS two servers cannot acquire one live lease
PASS lease release permits immediate acquisition by next server
PASS memory collects persist only at autosave boundary
PASS failed mutation discards the entire candidate
PASS throwing and yielding mutations cannot commit
PASS concurrent updates are rejected while the write yields
PASS durable commit becomes visible only after storage succeeds
PASS repeated transform does not rerun gameplay mutation
PASS response loss after commit retries the same transaction once
PASS exhausted write retries preserve old memory and freeze subsequent writes
PASS ambiguous remote commit is never overwritten by stale shutdown save
PASS autosave renews the lease even without gameplay changes
PASS expired lease refuses even memory grants and kicks session
PASS changed owner cannot be overwritten before local expiry
PASS revision fence refuses stale same-owner snapshot
PASS expired lock can be acquired by a new server without reset
PASS leaving during load cancels lease acquisition
PASS close saves and releases loaded profiles
PASS real Core collection, sale and cosmetic survive a released session
PASS real Core failed durable pack does not consume or reroll the in-memory pack
PASS Ready distinguishes loading, active, busy, suspended and closing sessions
PASS release waits for an in-flight mutation and saves its latest candidate
PASS release wait is bounded when an in-flight write cannot finish
PASS owner change after lost commit response still marks the world grant uncertain
ProfileStore: 31 tests passed
PASS all 64 zero-ID presets stay hidden and cannot prompt
PASS duplicate numeric product IDs are refused
PASS unrecognized random product kinds are refused
PASS receipt and coin grant commit together and replay only once
PASS distinct purchases of the same SKU grant distinct fixed amounts
PASS failed durable save never acknowledges or mutates visible rewards
PASS ambiguous commit resumes from durable receipt after reconnect without duplicate
PASS retired mapping and globally disabled storefront still honor paid receipts
PASS unknown product and malformed receipts remain unacknowledged
PASS disconnected buyer is retried on next join
PASS receipt waits for asynchronous join profile load
PASS receipt wait is bounded if profile never becomes ready
PASS Studio SESSION and DEVELOPMENT can never acknowledge real purchases
PASS fixed-item payment works with low level, full bag and expired world item
PASS claim fails with full bag and preserves permanent delivery
PASS paid item sale alone never creates a paid random pack
PASS claim storage failure preserves delivery and does not unlock album
PASS fixed level upgrades immediately without spending coins
PASS late level receipt at maximum grants advertised fixed compensation
PASS fixed cosmetic grants precisely its ID with deterministic duplicate threads
PASS snapshot includes real numeric product IDs and excludes retired offers
PASS server validates price and allows at most one active prompt
PASS prompt finish only unlocks UI and never grants purchases
PASS failed or malformed price metadata prevents prompting
PASS disconnect or profile busy during product-info yield prevents prompt
PASS preemptive ledger closure leaves a reserve for already-paid receipts
PASS hard ledger limit never prunes old payments or acknowledges missing grant
PASS profile migration preserves deliveries, paid provenance and competitive records
PASS legacy version 1 profiles gain delivery and contract fields
PASS migration refuses unknown or malformed paid deliveries instead of deleting them
PASS receipt waits for a temporarily unknown persistence mode
PASS configuration is snapshotted and callbacks cannot undo a persisted delivery
PASS real ProfileStore atomically persists purchase contents and receipt under its lease
PASS real lost response, lease expiry and fresh session cannot duplicate a paid grant
Commerce: 34 tests passed; real Roblox billing not exercised.
PASS: 271 contract behavior checks; Roblox visuals/physics remain untested.
PASS: 49 ranking behavior checks; live DataStore/network integration remains a Studio/published-place gate.
ASPI FOLIE 4.0.0 started. See the Studio release-check report before public launch.
PASS: 87 actual-Main integration smoke checks with engine/World adapters; no Studio/physics/live-API claim.
{"place": "<project>/dist/ASPI_FOLIE_v4.0.rbxlx", "scripts": 17, "models": 89, "template_parts": 1390, "validation": "XML parsed; source roundtrip exact; model references valid. Roblox Studio execution pending."}
Offline checks completed. Execute docs/TESTS_STUDIO.md in the real engine before public launch.

```


## Version 2.0 — ce qui a été vérifié hors moteur

- `tests/runtime_smoke_spec.lua` : 139 contrôles avec le vrai `Main.server.lua`, dont le vol par souffle (3 objets tombés, bouclier, mode paisible), l'invitation et l'acceptation d'un duel, le score par capture, la fin du duel avec trophée, la projection dans le classement et le rafraîchissement des panneaux muraux.
- `tests/core_spec.lua` : 29 tests, dont `dropFromBag` (jamais d'objet payé), `duelResult` et `setPeaceful`, avec migration des anciens profils (trophées à 0, rivalité activée par défaut).
- `luau-analyze` (analyseur officiel Luau) sur le client, le monde, le serveur et les duels : aucune variable globale inconnue, aucune erreur de syntaxe Luau.
- Relecture API Roblox du client et du monde (caméra, particules, UI, éclairage) : deux défauts trouvés et corrigés avant livraison.
- Non exécuté ici : rendu réel, ressenti de la caméra, performances des particules sur téléphone, réseau à plusieurs joueurs. Voir `TESTS_STUDIO.md`, section Rivalité.

## Version 3.0 — ce qui a été vérifié hors moteur

- `tests/core_spec.lua` : 33 tests, dont sacs indépendants (12 paliers), packs révélant un objet (pity conservé, doublons → fils), chambre forte (contournement du niveau, pass à grant unique), missions du jour (rotation, réclamation unique), marché (dépôt, paiement, livraison, refus des objets payés, retour après annulation malgré le garde-fou anti-rejeu).
- `tests/runtime_smoke_spec.lua` : 167 contrôles avec le vrai `Main.server.lua` : vol, duel, phrases rapides, agrandissement du sac chez Mado, réclamation de mission, mise en vente / achat / refus d'annulation par un tiers au marché, apparition du butin de la chambre forte, blocage sans pass puis aspiration avec pass, aspiration à plusieurs emplacements.
- `luau-analyze` sur le client, le monde, le serveur, le marché et le cœur : aucune variable globale inconnue.
- Relecture API Roblox par un second relecteur : quatre défauts logiques trouvés et corrigés (retour d'un objet du marché, libération d'une capture côté client, objets de la chambre forte affichés « verrouillés », place du sac avec plusieurs captures simultanées).
- Non exécuté ici : rendu, ressenti de la caméra, performances des particules sur téléphone, réseau à plusieurs joueurs, animations Roblox (cheer). Voir `TESTS_STUDIO.md`.


## Version 4.0 : maison, hall, auras

Deux tests supplémentaires exécutent le **vrai code** de la version 4.0 sous l'adaptateur moteur `tests/roblox_mock.lua` (Vector3/CFrame complets, instances, attributs, signaux, services simulés) :

- `tests/world_spec.lua` construit la maison réelle avec `World.Build`, puis vérifie : budget de pièces, tailles et positions finies, matériaux valides, absence de plaques, 30 emplacements d'objets par pièce et 20 dans la chambre forte, tous à l'intérieur de leur pièce et hors des empreintes du mobilier, distance minimale entre emplacements, couloirs de portes libres, huit portes de niveau avec leurs attributs, invite de Mado à portée, tableaux remplis puis vidés (avatars, noms, scores compacts, plaque du champion), effets de lumière, aperçus de l'album, 62 objets posés au sol avec l'aura de leur rareté, équipement des sept châssis (soudures, attributs `AuraTier`/`AuraColor`), souffle, bulle de chat, remplacement de la statue par un `DEC_STATUE` importé, reconstruction et destruction.
- `tests/auras_spec.lua` charge le module client `Auras.lua` : sept styles, construction par palier, animation sur 90 images (géométrie finie et proche du joueur), ondes de choc nettoyées, masquage à distance, mode effets réduits, changement de palier, retrait et perte de personnage.

Sortie attendue :

```
PASS: 24219 World.lua v4 checks under the engine adapter; rendering, physics and Studio remain untested.
PASS: 814 client aura checks under the engine adapter; particles, beams and rendering remain a Studio gate.
```

`tools/export_room.lua` et `tools/render_room.py` produisent les aperçus `art/ASPI_FOLIE_maison_*.png` à partir de cette même construction. Ce sont des rendus d'atelier (couleurs plates, pas de textures ni d'ombres Roblox), utiles pour contrôler la disposition, pas des captures de Studio.

Restent à valider dans Roblox Studio et sur appareils : le rendu réel des matériaux et de la lumière, la lisibilité des tableaux muraux (SurfaceGui, vignettes `rbxthumb`), le coût des auras à huit joueurs sur téléphone, la caméra dans les pièces à plafond (les plafonds sont solides : la caméra se rapproche au lieu de traverser), et le comportement du `MeshPart` importé.
