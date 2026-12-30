# Balance · iPhone

Application SwiftUI en français pour iPhone sous iOS 17 ou ultérieur. Utiliser Xcode 16 ou plus récent sur Mac. Le site à la racine du dépôt reste indépendant.

## Essayer

1. Ouvrir `Balance.xcodeproj`. Aucun paquet à télécharger.
2. Choisir le schéma **Balance Démo** et un simulateur iPhone. Lancer avec ⌘R. L’argument `-demo` charge des exemples en mémoire, sans ouvrir le carnet SwiftData, reprendre le vrai chrono ni lancer d’activité en direct. Le canevas de `BalanceApp.swift` utilise aussi ces exemples.
3. Choisir **Balance** pour conserver ses propres données. Le premier lancement inclut trois recettes et six équipements.

## Installer sur un iPhone personnel

1. Dans les réglages de Xcode, ajouter son compte Apple. Brancher et déverrouiller l’iPhone, approuver le Mac et activer le mode développeur dans Réglages → Confidentialité et sécurité si iOS le demande.
2. Dans **Signing & Capabilities** des cibles Balance et BalanceLive, activer la signature automatique et choisir la même équipe personnelle. Si nécessaire, remplacer les identifiants par des valeurs uniques, par exemple `fr.monidentifiant.Balance` et `fr.monidentifiant.Balance.Live`. Le second doit commencer par le premier suivi d’un point.
3. Sélectionner le schéma **Balance**, choisir l’iPhone et lancer avec ⌘R. Avec une équipe personnelle gratuite, il peut être nécessaire de signer à nouveau après sept jours. Exporter le carnet avant toute désinstallation.

## Données et synchronisation

SwiftData enregistre le carnet localement. Chaque tasse garde une copie de la recette et de son plan. Le chrono sauvegarde ses dates sur l’appareil. Les photos sont réduites avant enregistrement. L’export JSON inclut les photos et notes personnelles en clair. Il est destiné à Balance pour iPhone et ne lit pas les exports IndexedDB du site.

La synchronisation iCloud est facultative et désactivée par défaut. Pour une équipe disposant des droits nécessaires, ajouter à la cible Balance la capacité iCloud avec CloudKit et un conteneur privé, activer les notifications distantes dans Background Modes et ajouter `BALANCE_ICLOUD` aux conditions de compilation actives. Vérifier la connexion iCloud des appareils. SwiftData utilise alors la configuration CloudKit automatique. Une révision couvre tout le carnet, sans fusion des modifications concurrentes. Exporter avant activation et éviter deux modifications hors ligne simultanées. Vérifier le schéma du conteneur avant distribution.

## Repères et limites

Les temps, poids cumulés, températures et réglages initiaux proviennent de `../data.js`. Les gestes sont estimés à 5 g/s et les tourbillons à trois secondes, comme dans `../app.js`. Ces indications ne mesurent pas le débit. Observer la balance et la fin de l’écoulement. Le K6 utilise 60 clics par tour. Les conseils de dégustation sont des hypothèses à essayer séparément.

Les sons et vibrations nécessitent l’application au premier plan. La durée repose sur les dates de début et de pause. Sur l’écran verrouillé, iOS anime la durée. Quand les instructions expirent faute de rafraîchissement, l’activité invite à rouvrir Balance. Dynamic Island dépend du modèle et des autorisations système.

## Vérification sur Mac

Avec deux simulateurs installés de tailles différentes (par exemple SE et Pro Max), exécuter `./verifier.sh` ou lancer les tests avec ⌘U dans Xcode. Le script utilise Python 3 et les outils de Xcode. Les résultats d’interface conservent les captures dans le rapport de tests Xcode.

- Comparer les quatre onglets, les étapes et la dégustation en clair et sombre, puis avec la taille de texte maximale et Réduire les animations.
- Vérifier les cibles de la recette Style Hoffmann à 00:45 (ajout de 50 g, cumul de 100 g), le passage en attente à 00:55, puis la pause et la reprise.
- Sur iPhone, vérifier les signaux, VoiceOver, la mise en veille, le verrouillage, la reprise après interruption, les photos et les activités en direct.
- Vérifier l’export puis l’import sur un carnet de test. L’import remplace le carnet après confirmation.
