# Besoins API frontend restants

Les parcours Flutter de connexion, inscription, restauration de session, déconnexion et choix facultatif d’université utilisent les routes et contrats présents dans `api/` et `api/openapi.yaml` :

- `POST /api/auth/register` accepte `fullName` (1–120 caractères après trim), `email` (254 caractères maximum, normalisé en minuscules), `password` (8–128 caractères) et `universityId` facultatif. Une université fournie doit exister et être active.
- `POST /api/auth/login`, `POST /api/auth/refresh` et `POST /api/auth/logout` sont intégrés. Le refresh token est conservé en stockage sécurisé ; l’access token reste en mémoire.
- `GET /api/users/me` restaure les informations publiques du compte avec un Bearer access token. Au redémarrage, Flutter renouvelle d’abord le refresh token conservé, puis charge le profil courant.
- `GET /api/universities?page=…&limit=100` alimente le champ facultatif. Flutter charge chaque page et présente les états chargement, erreur/reprise, liste vide et liste chargée.

## Récupération de mot de passe — reportée

L’interface affiche « Bientôt disponible ». L’API ne définit pas de route de récupération, de corps de requête ni de réponse pour ce parcours. Aucun appel n’est effectué et ce parcours reste hors de l’issue #22.

## Découverte et profils publics (#23)

Les routes de recherche et profil public existent dans `api/openapi.yaml` et sont montées dans `api/src/app.ts` : `GET /api/subjects`, `GET /api/tutors` et `GET /api/tutors/{id}`. L’application ne suppose pas de filtre ni de champ hors de ces contrats.

Besoins qui restent hors du contrat actuel :

- `GET /api/tutors` ne définit aucun paramètre de texte : ses paramètres sont `subjectId`, `minRating`, `dayOfWeek`, `page`, `limit` et `sort`. Le champ de recherche Flutter filtre donc localement les tuteurs déjà chargés par nom et matières, avec une exploration bornée aux cinq premières pages (100 profils). Le contrat API devrait ajouter un paramètre texte recherchant dans le nom, les matières et la biographie pour permettre une recherche complète et paginée.
- Aucun filtre d’établissement explicite : la portée université/globale est déterminée par le compte connecté. `GET /api/universities` ne change pas la portée de recherche.
- La carte de recherche ne contient pas les horaires, seulement les champs tutor card décrits par OpenAPI. L’UI demande donc d’ouvrir le profil pour consulter les disponibilités.
- Le profil public renvoie les disponibilités récurrentes, mais ni les exceptions datées ni `averageRating` / `reviewCount`; les exceptions ne sont donc pas présentées comme des indisponibilités confirmées. Les agrégats apparaissent sur la carte de recherche uniquement lorsqu’ils y sont fournis.
- Aucun endpoint public ne liste les avis détaillés. Le profil signale leur indisponibilité plutôt que d’afficher des données inventées.
- `POST /api/session-requests` n’existe pas encore dans OpenAPI/runtime. L’action « Demander une séance » est désactivée et le parcours est reporté en **V2**.

## Parcours #25 — V2

Décision de l’équipe : aucun parcours de demandes, séances, avis, litiges, notifications ou administration n’est implémenté dans l’application V1. Les routes API correspondantes sont absentes de l’OpenAPI et du runtime. L’interface V1 affiche l’écran partagé « Bientôt disponible » ou un bouton désactivé portant ce libellé; elle ne contient aucun repository, Cubit ou mock pour ces parcours. Le comportement V2 sera défini lorsque les routes API seront disponibles.

## Accueil apprenant

- `GET /api/tutors` applique déjà le périmètre universitaire du compte (même université et profils globaux). Il n’existe pas de filtre permettant de parcourir toutes les universités; l’accueil ne prétend donc pas proposer une recherche interuniversitaire.
- Les cartes `GET /api/tutors` ne contiennent pas le niveau d’étude; l’accueil affiche « Niveau d’étude : Bientôt disponible » au lieu d’inventer une valeur.
- La cloche de notifications n’a pas de compteur non lu disponible en V1. Le compteur de la maquette n’est pas affiché et l’entrée notifications mène à l’écran V2.
- Les prochaines séances n’ont pas de route listant les séances de l’apprenant. Le bloc affiche « Bientôt disponible » jusqu’à la V2.

## Profil tuteur (#26)

Les routes du profil propriétaire, du catalogue de matières, des disponibilités hebdomadaires, des exceptions datées, de publication et de masquage existent dans OpenAPI et le runtime (`api/src/app.ts`, `api/src/modules/tutors/tutor.routes.ts`). L'application envoie uniquement les champs acceptés par les schémas réels. Les champs/présentations suivants n'ont pas de persistance API et restent des besoins à confirmer avec Dan :

- Le champ « niveau d’étude » des maquettes n’existe ni dans `TutorProfile` ni dans le corps de `PUT /api/tutors/me/profile`. L’interface permet de choisir une valeur temporaire mais précise qu’elle n’est pas enregistrée; aucun mode ne prétend la persister.
- Les maquettes affichent une période de validité `validFrom`/`validUntil` pour un créneau récurrent. `POST/PATCH /api/tutors/me/availabilities` ne reçoit que `dayOfWeek`, `startTime`, `endTime`, `timeZone`. La version frontend conserve donc des créneaux hebdomadaires sans période.
- Les maquettes proposent un motif pour une exception. Le contrat `POST/PATCH /api/tutors/me/exceptions` ne prévoit pas de champ `reason`. La version frontend n’enregistre que date, type, fuseau horaire et éventuellement les heures.
- L’API permet de lire le statut `SUSPENDED`, mais aucune route d’administration de suspension/rétablissement n’est fournie; le frontend affiche la suspension et ne propose pas de publication.
