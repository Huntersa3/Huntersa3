# Sauvegardes de la version de lancement

`src/server/ProfileStore.lua` sauvegarde le profil complet : argent, niveau, cuve,
collection, modules, cosmétiques, packs et compteurs. Ce module reste côté serveur.

## Modes explicites

- **SESSION** : mode par défaut dans Studio. Aucune requête DataStore ; les données
  disparaissent quand le serveur de test s'arrête. Ce comportement est volontaire.
- **DEVELOPMENT** : Studio avec `Config.STUDIO_PERSISTENCE = true`, accès API Studio
  activé et `STUDIO_DATASTORE_NAME` distinct du magasin de production.
- **LIVE** : expérience publiée. Toute erreur de chargement refuse la session ;
  elle ne crée jamais un profil temporaire qui écraserait les données précédentes.

L'accès API Studio n'est nécessaire qu'au mode DEVELOPMENT. Une configuration qui
utilise le même nom de datastore pour DEVELOPMENT et LIVE est refusée.

## Transactions et baux

Chaque acquisition utilise `UpdateAsync`, un jeton de session unique et un bail de
120 secondes. Un autre serveur ne peut pas acquérir un bail encore actif. Toutes
les écritures vérifient le jeton et une révision. Le serveur refuse les actions
dès l'expiration de son bail ; un changement de propriétaire ferme sa session.

L'autosauvegarde s'exécute toutes les 30 secondes et renouvelle le bail. Les
collectes ordinaires peuvent être conservées uniquement en mémoire jusqu'à cette
écriture. Une interruption brutale peut donc perdre les dernières collectes
ordinaires non sauvegardées. Une vente, amélioration, ouverture de pack ou collecte
rare doit appeler `Update(player, mutation, true)` : le profil candidat est
sauvegardé avant de remplacer le profil visible.

Les mutations sont exécutées une seule fois sur une copie isolée. Elles doivent
être pures, retourner `true, résultat` pour réussir et ne jamais céder l'exécution.
Une mutation qui échoue, lève une exception ou fait un `yield` ne peut pas modifier
le profil courant. Pendant un appel DataStore, les actions concurrentes du même
joueur sont refusées ; elles ne sont pas mises dans une file d'attente.

Les essais réseau réutilisent le même candidat et identifiant de transaction. Un
tirage de pack n'est donc pas rejoué à chaque tentative de sauvegarde.

## Échec réseau ambigu

Une erreur peut se produire après l'enregistrement distant mais avant sa réponse.
Après épuisement des tentatives, le module ne peut pas savoir si l'action a été
enregistrée. Il conserve l'ancien état mémoire, retourne
`false, {message = ..., persistenceUncertain = true}` et bloque les écritures
suivantes. Il ne tente pas une sauvegarde finale de l'ancien profil, car cela
pourrait annuler une action réellement enregistrée. Le joueur doit se reconnecter
après expiration du bail pour recharger la version faisant autorité.

Le code monde doit traiter ce résultat explicitement pour une capture rare :
l'instance concernée ne doit pas être immédiatement rendue disponible à d'autres
joueurs. La sauvegarde du profil et l'état d'un objet de la scène ne constituent
pas une transaction distribuée. Aucun traitement de paiements Robux ou garantie
« exactement une fois » de bout en bout n'est fourni par ce module.

Dans cette version, `Commerce.lua` s'appuie sur ces transactions de profil pour
enregistrer ensemble chaque livraison payée et son reçu permanent. Son protocole,
ses limites d'historique et sa recette sont décrits dans `COMMERCE.md`.

## Sortie et fermeture

L'appelant réalise `Save(player, true)` puis `Remove(player)` à la sortie. La
libération bloque les nouvelles mutations et attend au maximum 25 secondes une
écriture déjà en cours, puis utilise le profil le plus récent pour sauver/libérer.
`Close()` démarre les sauvegardes de joueurs en parallèle et attend au maximum
25 secondes. Une sauvegarde finale en échec laisse le bail expirer naturellement.
Une ancienne session ne peut pas libérer le bail acquis par une nouvelle session.

`Get(player)` renvoie le profil courant **en lecture seule par convention**.
Toute modification doit passer par `Update`. `Core.snapshot(profile)` produit le
contenu destiné au client ; ce n'est pas le format complet de sauvegarde.
`Ready(player)` retourne `booléen, message` sans attendre : il permet de refuser le
démarrage d'un contrat si le profil est absent, occupé, suspendu ou en fermeture.

## Vérifications

Depuis la racine du projet : `texlua tests/profile_spec.lua` ou
`lua tests/profile_spec.lua` (Lua 5.3+). Le module accepte un troisième argument
`deps` dans `ProfileStore.new(Config, core, deps)` pour injecter un faux backend,
une horloge et un ordonnanceur. Les tests couvrent les migrations, baux concurrents,
révisions, mutations isolées, retours réseau perdus, fermeture et parcours réels
de Core. Ce sont des tests déterministes hors Roblox ; ils ne remplacent pas un
test Studio multijoueur puis un test publié sur un magasin DEVELOPMENT séparé.
