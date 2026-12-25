import '../models/legal_document.dart';

// Both texts describe what the app and the server actually do. Change them
// with the code: what is sent, how often, how long it is kept, who sees it.

const _updatedOn = '24 décembre 2026';

const termsOfUse = LegalDocument(
  title: 'Conditions d\'utilisation',
  linkLabel: 'conditions d\'utilisation',
  updatedOn: _updatedOn,
  sections: [
    LegalSection(
      'Le service',
      'kaquiz vous montre sur une carte la dernière position connue des amis '
          'que vous avez acceptés, et leur montre la vôtre. C\'est un projet en '
          'test : le service peut changer, être interrompu ou s\'arrêter à tout '
          'moment.',
    ),
    LegalSection(
      'Votre compte',
      'Vous vous connectez avec un compte Google dont l\'adresse e-mail est '
          'vérifiée. Vous êtes responsable de l\'usage qui est fait de votre '
          'compte et de votre téléphone.',
    ),
    LegalSection(
      'Le respect des autres',
      'N\'ajoutez que des personnes qui savent ce qu\'est kaquiz et qui '
          'acceptent de partager leur position avec vous. Il est interdit '
          'd\'utiliser kaquiz pour suivre quelqu\'un à son insu, le surveiller '
          'ou le harceler. Choisissez un nom qui n\'usurpe l\'identité de '
          'personne.',
    ),
    LegalSection(
      'Des positions approximatives',
      'Les positions dépendent du GPS et du réseau de chaque téléphone : elles '
          'peuvent être imprécises ou anciennes, et l\'heure à laquelle elles '
          'ont été reçues est toujours affichée. Ne comptez pas sur kaquiz en '
          'cas d\'urgence ni pour veiller à la sécurité de quelqu\'un.',
    ),
    LegalSection(
      'Sans garantie',
      'kaquiz est fourni tel quel, sans garantie de disponibilité ni '
          'd\'exactitude. Dans la limite permise par la loi, son éditeur n\'est '
          'pas responsable des conséquences d\'une position inexacte ou d\'une '
          'interruption du service.',
    ),
    LegalSection(
      'Vos données',
      'Ce que kaquiz collecte, pourquoi et pour combien de temps est décrit '
          'dans la politique de confidentialité.',
    ),
    LegalSection(
      'Modifications',
      'Ces conditions peuvent évoluer ; la date de leur dernière mise à jour '
          'figure en haut de cette page. Continuer à utiliser kaquiz après une '
          'modification vaut acceptation des nouvelles conditions.',
    ),
  ],
);

const privacyPolicy = LegalDocument(
  title: 'Politique de confidentialité',
  linkLabel: 'politique de confidentialité',
  updatedOn: _updatedOn,
  sections: [
    LegalSection(
      'En bref',
      'kaquiz partage votre position uniquement pendant que l\'app est ouverte, '
          'et uniquement avec les amis que vous avez acceptés. Pas de '
          'publicité, pas de revente de données.',
    ),
    LegalSection(
      'Ce que Google nous transmet',
      'À la connexion, Google nous transmet votre identifiant Google, votre '
          'nom, votre adresse e-mail et votre photo de profil. Nous ne recevons '
          'jamais votre mot de passe.',
    ),
    LegalSection(
      'Votre position',
      'Tant que kaquiz est ouverte à l\'écran, elle envoie votre position '
          '(latitude et longitude) au serveur toutes les 5 secondes. Elle '
          's\'arrête dès que l\'app passe en arrière-plan : kaquiz ne suit '
          'jamais votre position en arrière-plan. Le serveur ne garde que votre '
          'dernière position, chaque envoi remplaçant le précédent. La '
          'précision de la position reste sur votre téléphone, où elle sert '
          'aux alertes de proximité.',
    ),
    LegalSection(
      'Votre journée',
      'Si « Partager ma journée » est activé (c\'est le réglage par défaut), le '
          'serveur garde les lieux où vous vous êtes arrêté, avec vos heures '
          'd\'arrivée et de départ, pendant 24 h. Vos amis les voient avec « Voir '
          'sa journée ». Si vous désactivez ce réglage dans Profil, tous les '
          'lieux enregistrés sont effacés aussitôt.',
    ),
    LegalSection(
      'Qui voit quoi',
      'Vos amis voient votre nom, votre photo, votre dernière position et '
          'l\'heure à laquelle elle a été reçue, ainsi que votre journée si vous '
          'la partagez. Une personne qui connaît votre adresse e-mail exacte '
          'peut vous trouver : elle voit alors votre nom et votre photo, et peut '
          'vous envoyer une demande d\'ami. Personne d\'autre ne voit votre '
          'position. Retirer un ami lui retire cet accès immédiatement.',
    ),
    LegalSection(
      'Demandes et signes',
      'Le serveur garde les demandes d\'amis en attente jusqu\'à ce qu\'elles '
          'soient acceptées ou refusées, ainsi que les signes (« Faire signe ») '
          'échangés avec vos amis.',
    ),
    LegalSection(
      'Services tiers',
      'Google gère la connexion. Les fonds de carte viennent de CARTO ou '
          'd\'OpenStreetMap, qui reçoivent la zone de carte affichée et votre '
          'adresse IP. Les noms des lieux de la journée sont calculés par le '
          'service de géocodage de votre téléphone (Apple ou Google), qui en '
          'reçoit les coordonnées.',
    ),
    LegalSection(
      'Sur votre téléphone',
      'Votre session est gardée dans le stockage sécurisé du téléphone. Elle '
          'dure 7 jours et elle est effacée quand vous vous déconnectez.',
    ),
    LegalSection(
      'Gérer vos données',
      'Dans Profil, vous pouvez modifier votre nom, cesser de partager votre '
          'journée et vous déconnecter ; dans Amis, retirer un ami. La '
          'suppression du compte n\'est pas encore disponible dans l\'app.',
    ),
  ],
);
