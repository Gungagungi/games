# God Survival

Jeu d'action 3D pour clavier et souris. Le projet autonome est dans `godot/` et utilise Godot 4 avec le moteur de rendu Compatibility. Ouvrir `godot/project.godot` et lancer la scène principale, ou exécuter `godot --path godot` depuis ce dossier.

Les décors et modèles sont construits dans `scenery.gd`. Les règles de campagne, le combat et les interactions sont dans `main.gd`. La progression est sauvegardée dans `user://progression.cfg` selon les règles de `progress.gd`.

GitHub Pages exporte le jeu avec le preset `Web` pendant le déploiement du portail. Pour vérifier l’export localement, créer un dossier de sortie puis lancer `godot --headless --path godot --export-release Web /chemin/vers/sortie/index.html`. Servir cette sortie par HTTP sur localhost pour la tester.
