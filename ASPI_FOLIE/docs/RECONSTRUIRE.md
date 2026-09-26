# Reconstruire les fichiers

Aucun outil de développement supplémentaire n’est nécessaire pour ouvrir la place livrée dans Roblox Studio. Les commandes suivantes servent à modifier les sources et à régénérer les livrables.

Python3.11+, les paquets de requirements-tools.txt, et Lua5.3+ ou texlua sont utilisés. Les polices des guides et rendus sont incluses dans tools/fonts avec leur notice.

```sh
python -m pip install -r requirements-tools.txt
python tools/generate_catalog.py
python tools/generate_models.py
python tools/stylize_models.py   # couleurs saturées « Roblox » (idempotent)
python tools/build_place.py
python tools/run_checks.py
python tools/export_models.py
python tools/render_models.py
texlua tools/export_room.lua
python tools/render_room.py
python tools/generate_audio.py
python tools/build_guide.py
```

Le constructeur de place utilise uniquement la bibliothèque standard Python. Le rendu et la synthèse sonore utilisent les dépendances indiquées. Les tests Lua utilisent des services simulés. La génération de la salle exportée utilise une simulation mathématique, sans reproduire le moteur Roblox.

Les modèles se trouvent dans assets3d/models.json, les paramètres dans Config.lua et les produits dans ProductConfig.lua. Ne modifie pas les identifiants déjà vendus. Ne remplace pas un modèle personnalisé en régénérant sans garder une copie de ta place.

Le fichier default.project.json permet également une synchronisation Rojo : AssetFactory installe les modèles absents à partir d’AssetManifest. Regénère d’abord cette dernière avec build_place.py. Les assets que tu modifies seulement dans Studio ne sont pas automatiquement exportés vers les sources.
