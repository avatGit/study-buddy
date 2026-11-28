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

- Aucun filtre texte libre dans `GET /api/tutors`; la recherche Flutter choisit une matière connue via `subjectId`.
- Aucun filtre d’établissement explicite : la portée université/globale est déterminée par le compte connecté. `GET /api/universities` ne change pas la portée de recherche.
- La carte de recherche ne contient pas les horaires, seulement les champs tutor card décrits par OpenAPI. L’UI demande donc d’ouvrir le profil pour consulter les disponibilités.
- Le profil public renvoie les disponibilités récurrentes, mais ni les exceptions datées ni `averageRating` / `reviewCount`; les exceptions ne sont donc pas présentées comme des indisponibilités confirmées. Les agrégats apparaissent sur la carte de recherche uniquement lorsqu’ils y sont fournis.
- Aucun endpoint public ne liste les avis détaillés. Le profil signale leur indisponibilité plutôt que d’afficher des données inventées.
- `POST /api/session-requests` n’existe pas encore dans OpenAPI/runtime. L’action « Demander une séance » reste désactivée jusqu’à livraison de cette API (#25/backend #14).
