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

Dans Réglages → Sauvegarde automatique, sélectionner un dossier privé dans iCloud Drive. L’autorisation reste sur cet appareil. Balance écrit un fichier JSON par jour de semaine et par installation après les modifications, avec au maximum sept fichiers. La date affichée confirme l’écriture dans le dossier. Vérifier la fin du transfert dans Fichiers. Sur un nouvel appareil, importer la copie la plus récente avant de configurer les sauvegardes. L’import remplace le carnet. Le chrono en cours reste local.

Dans Réglages → Matériel, ouvrir la première fiche pour choisir le K6, un autre moulin avec un réglage libre ou du café déjà moulu. Le guide reste conçu pour le café filtre manuel avec papier, balance et versements successifs.

La synchronisation iCloud est facultative et désactivée par défaut. Pour une équipe disposant des droits nécessaires, ajouter à la cible Balance la capacité iCloud avec CloudKit et un conteneur privé, activer les notifications distantes dans Background Modes et ajouter `BALANCE_ICLOUD` aux conditions de compilation actives. Vérifier la connexion iCloud des appareils. SwiftData utilise alors la configuration CloudKit automatique. Une révision couvre tout le carnet, sans fusion des modifications concurrentes. Exporter avant activation et éviter deux modifications hors ligne simultanées. Vérifier le schéma du conteneur avant distribution.

## Repères et limites

Les temps, poids cumulés, températures et réglages initiaux proviennent de `../data.js`. Chaque versement peut préciser sa durée, la hauteur du bec au-dessus de la surface et son trajet. Le débit cible est la différence entre les deux poids cumulés divisée par la durée. En mode automatique, Balance estime la durée à partir de 5 g/s ou de 4 g/s pour une torréfaction foncée reconnue ou une autre bouilloire. La durée est arrondie à la seconde supérieure et limitée par le geste suivant. Une rotation sans durée dure trois secondes au maximum. La première rotation du préréglage Hoffmann dure cinq secondes. Ces valeurs sont des points de départ ajustables. Les animations illustrent les consignes et ne simulent pas une mesure physique.

Dans Dégustation, ouvrir « Mes versements réels » pour saisir les quantités ajoutées, durées, hauteurs et trajets observés. Seules les saisies sont présentées comme des observations. Le chrono enregistre le temps total. Il n’y a pas de connexion Bluetooth à une balance. Depuis le Journal, « Comparer deux tasses » distingue les observations des cibles et « Tester une variante » part des cibles de la tasse sélectionnée. Observer la balance et la fin de l’écoulement. Le K6 utilise 60 clics par tour. Les conseils de dégustation sont des hypothèses à essayer séparément.

Les sons et vibrations nécessitent l’application au premier plan. La durée repose sur les dates de début et de pause. Sur l’écran verrouillé, iOS anime la durée. Quand les instructions expirent faute de rafraîchissement, l’activité invite à rouvrir Balance. Dynamic Island dépend du modèle et des autorisations système.

## Vérification sur Mac

Avec deux simulateurs installés de tailles différentes (par exemple SE et Pro Max), exécuter `./verifier.sh` ou lancer les tests avec ⌘U dans Xcode. Le script utilise Python 3 et les outils de Xcode. Les résultats d’interface conservent les captures dans le rapport de tests Xcode.

- Comparer les quatre onglets, les étapes et la dégustation en clair et sombre, puis avec la taille de texte maximale et Réduire les animations.
- Vérifier les cibles de la recette Style Hoffmann à 00:45 (ajout de 50 g, cumul de 100 g), le passage en attente à 01:00, puis la pause et la reprise.
- Sur iPhone, vérifier les signaux, VoiceOver, la mise en veille, le verrouillage, la reprise après interruption, les photos et les activités en direct.
- Vérifier l’export puis l’import sur un carnet de test. L’import remplace le carnet après confirmation.


## Importer une fiche depuis une IA

Dans Préparer → … → Importer une recette, ou Cafés → icône de presse-papiers, copier le prompt et le coller dans l’assistant de son choix avec la demande ou la photo. Vérifier ce qui est partagé avec ce service. Balance n’envoie ni le carnet ni les photos à un serveur. En revenant dans Balance, utiliser Coller ou ouvrir un fichier JSON ou texte UTF-8 de 64 Ko maximum. Relire le brouillon, en particulier le poids cumulé, les durées, le stock et le réglage du moulin. Seul Enregistrer crée la fiche.

Les exemples et la liste des champs sont dans ExchangeKind. Une fiche est indépendante de la sauvegarde complète du carnet. Les identifiants sont toujours créés localement. Un sachet sans statut est considéré ouvert, sauf si le reste vaut zéro. Une recette sans réglage utilise les réglages par défaut du moulin sélectionné.

## Contrôles de distribution

Le schéma Balance Release utilise la configuration Release pour l’exécution. Le schéma Balance reste le schéma principal de test et d’archivage. Avant distribution, vérifier la signature des deux cibles, le rapport de confidentialité de l’archive, l’absence du mode démo en Release et les captures de l’interface française. Héberger la politique de confidentialité et une page d’assistance avant de saisir les URL dans App Store Connect. Vérifier sur appareil les activités en direct, la photothèque, la sauvegarde iCloud Drive, l’analyse locale et VoiceOver. Le déploiement CloudKit reste une décision séparée.
