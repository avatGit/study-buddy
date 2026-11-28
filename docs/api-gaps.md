# Écarts API pour les écrans StudyBuddy

Destinataire : Dan. Audit documentaire uniquement, sans modification de `api/` ni de `app/`.

## Méthode et légende

J’ai comparé le brief `docs/design.pdf` (pages 1–8, règles métier et catalogue de routes), `docs/roadmap.md`, `docs/team-decisions.md`, `docs/backend-architecture.md`, `docs/frontend-architecture.md`, `api/openapi.yaml`, les routeurs réellement montés dans `api/src/app.ts`, les modules/modèles et tests présents dans `api/src/` et `api/test/`. Les 40 maquettes examinées sont les fichiers `StudyBuddy (1)/01…40` listés dans les sections ci-dessous.

- **EXISTE et conforme** : route présente dans OpenAPI et implémentée/montée avec le comportement attendu par les documents approuvés.
- **EXISTE mais incomplet** : une partie seulement du besoin est couverte, ou le besoin UI dépasse la route présente.
- **ABSENT** : aucune opération correspondante dans OpenAPI ni route/module d’exécution. Un contrat uniquement proposé dans le brief / l’architecture ne rend pas la route disponible.
- « Body/réponse non spécifié » signifie que les sources consultées ne définissent pas ce détail : il faut le convenir avant l’intégration, pas le deviner côté Flutter.

## Résultat exécutif

OpenAPI et le code monté concordent sur l’authentification, le catalogue universités/matières, la recherche et les profils/disponibilités tuteurs. Le code monte exactement `/api/auth`, `/api/subjects`, `/api/tutors`, `/api/universities`, `/api/users` et `/health` (`api/src/app.ts:34-43`). Il n’existe aucun routeur monté pour demandes, séances, avis, notifications ou administration. `docs/backend-architecture.md:66` le dit explicitement : son catalogue comprend les routes V1 planifiées et OpenAPI décrit les routes actuellement montées.

Le schéma de données et les règles produit décrivent bien les cycles à venir (expiration à 48 h, contre-proposition, conflit au moment d’accepter, séance, déclaration, litige et avis), mais on ne trouve dans `api/src/modules/` que les modules auth, users, universities, subjects, tutors et availability, sans modèles/services/routes pour session requests, sessions, disputes, reviews ou notifications. Les tests présents sont `app`, `auth`, `demo-seed`, `env`, `error-handler` et `tutors`; il n’y a donc pas de tests d’intégration des cycles absents.

## Priorité 1 — Recherche de tuteurs

Maquettes : `03 — Tutor Search & Results.png`, `03a — Tutor Search (Filter Drawer).png`, `03b — Tutor Search (Network Error).png`, plus les aperçus de recherche de `02 — Learner Home.png` et `02a — Learner Home (Empty States).png`.

| Besoin / opération | Body et réponse attendue | Erreurs métier et accès | État OpenAPI / exécution |
|---|---|---|---|
| Catalogue matières, `GET /api/subjects?page=&limit=` | Aucun body. `{items:[{id,name,code?,universityId?}],page,limit,total}`. Matières actives globales + celles de l’université du compte. | USER authentifié; 401; 422 pour query invalide. | **EXISTE et conforme**. OpenAPI `api/openapi.yaml:221-263`; route réellement montée `api/src/modules/subjects/subject.routes.ts:6-10`, contrôles dans `api/test/tutors.test.ts:737-831`. |
| Recherche, `GET /api/tutors?subjectId=&minRating=&dayOfWeek=&page=&limit=&sort=` | Aucun body. Page `{items:[{id,displayName,bio,universityId,subjects,averageRating,reviewCount}],page,limit,total}`. Filtres supportés : matière, seuil rating 0–5, jour hebdomadaire 0–6, pagination, tri `rating_desc|newest|name_asc`. `dayOfWeek` filtre les disponibilités récurrentes et ne tient pas compte des exceptions calendaires. | USER authentifié; retourne ACTIVE seulement, exclut son propre profil et limite à la portée université/globale; 401/422. Un ID de matière valide mais absent/inactif/hors portée donne une page vide. | **EXISTE et conforme**. OpenAPI `api/openapi.yaml:265-351`; validation `api/src/modules/tutors/tutor-search.schemas.ts:17-48`; test réel `api/test/tutors.test.ts:833-1066`. |
| État vide et erreur réseau | Ce sont des états client, pas des routes. Rejouer la même recherche après erreur transitoire; distinguer `items=[]` d’une erreur. | Aucun rôle supplémentaire. | **EXISTE et conforme** côté API pour liste vide et enveloppe d’erreur commune; l’API ne fournit pas de fixtures garanties de démonstration (voir besoins transversaux). |

## Priorité 2 — Profil public, profil tuteur et disponibilité

Maquettes : `04 — Public Tutor Profile.png`, `04a — Public Tutor Profile (Self Preview).png`, `04b — Public Tutor Profile (Paused).png`, `06 — Become a Tutor & Setup.png`, `20 — Tutor Availability & Date Exceptions Manager.png`.

| Besoin / opération | Body et réponse attendue | Erreurs métier et accès | État OpenAPI / exécution |
|---|---|---|---|
| Profil public, `GET /api/tutors/{id}` | Aucun body. `{id,displayName,bio,universityId,subjects:[{id,name,code?}],availabilities:[{id,dayOfWeek,startTime,endTime,timeZone}]}`. | USER authentifié et dans la portée; seulement ACTIVE. 404 pour absent, DRAFT, SUSPENDED ou hors portée; 422 ID invalide. | **EXISTE et conforme**. OpenAPI `api/openapi.yaml:353-382`; route `api/src/modules/tutors/tutor.routes.ts:41-42`; test `api/test/tutors.test.ts:569-719`. |
| Lire/enregistrer son profil, `GET/PUT /api/tutors/me/profile` | PUT `{displayName,bio,universityId?}` (`null` efface l’affiliation); retourne le profil propriétaire `{id,displayName,bio,universityId,subjectIds,status,createdAt,updatedAt}`; création 201, update 200. GET même shape. | USER propriétaire; GET 404 si non créé; PUT 422 pour validation / université inactive ou matières devenues hors portée; conflit 409 si profil déjà créé par concurrence. DRAFT/ACTIVE/SUSPENDED lisibles par propriétaire. | **EXISTE et conforme**. OpenAPI `api/openapi.yaml:384-457`; route `tutor.routes.ts:28-29`; tests `tutors.test.ts:211-321`. |
| Choisir les matières, `PUT /api/tutors/me/subjects` | `{subjectIds:[ObjectId,...]}` remplace toute la liste; réponse profil propriétaire. | USER propriétaire; seulement matières actives globales ou de son université; 422 si ID invalide, dupliqué, inactif ou hors portée. | **EXISTE et conforme**. OpenAPI `api/openapi.yaml:459-496`; route `tutor.routes.ts:30`; test `tutors.test.ts:322-419`. |
| Disponibilités récurrentes `GET/POST /api/tutors/me/availabilities`, `PATCH/DELETE /api/tutors/me/availabilities/{availabilityId}` | POST `{dayOfWeek,startTime,endTime,timeZone}`; PATCH mise à jour partielle; GET `{items:[...]}`; POST/PATCH renvoient l’item; DELETE 204. Heures locales `HH:mm`, jour 0=dimanche…6=samedi. | USER propriétaire; 404 ressource absente/d’un autre; 409 chevauchement d’horaires récurrents; 422 intervalle ou timezone invalide. | **EXISTE et conforme**. OpenAPI `api/openapi.yaml:499-622`; routes `tutor.routes.ts:31-34`; test `tutors.test.ts:420-487`. |
| Exceptions datées `GET/POST /api/tutors/me/exceptions`, `PATCH/DELETE /api/tutors/me/exceptions/{exceptionId}` | POST `BLOCK_DAY: {date,kind,timeZone}` ou `BLOCK_TIME` avec `startTime,endTime`; GET `{items:[...]}`; PATCH partiel; DELETE 204. Les exceptions bloquent, elles n’ajoutent pas d’heures. | USER propriétaire; 404 autre propriétaire/absent; 422 date locale, timezone ou intervalle invalide. Le serveur n’impose pas de non-chevauchement des blocages. | **EXISTE et conforme**. OpenAPI `api/openapi.yaml:624-761`; routes `tutor.routes.ts:35-38`; tests `tutors.test.ts:1078-1256`. |
| Publier/dépublier `POST /api/tutors/me/publish` et `/unpublish` | Sans body; réponse profil propriétaire. Publication DRAFT→ACTIVE; retrait ACTIVE→DRAFT. | USER propriétaire; publication requiert bio non vide, sujet actif et disponibilité récurrente; sinon 422. Mauvais état 409. Un profil SUSPENDED ne peut pas être réactivé par son propriétaire. | **EXISTE et conforme**. OpenAPI `api/openapi.yaml:763-818`; routes `tutor.routes.ts:39-40`; tests `tutors.test.ts:488-568`. |
| Avis visibles sur profil public, `GET /api/tutors/{id}/reviews` | Le brief/architecture attend une liste paginée d’avis non masqués; shape d’un avis non défini avec assez de précision dans le contrat cible consulté. | USER authentifié et dans la portée; 404 profil inaccessible. | **ABSENT** OpenAPI/runtime. Le profil/search expose uniquement les agrégats rating/count (modèle `api/src/modules/tutors/models/tutor-profile.ts:5-13,37-49`); aucun module review. Voir priorité Avis. |
| Profil « paused » / suspension par admin | L’owner peut lire son statut SUSPENDED; le public ne peut pas lire le profil suspendu. | Suspendre/restaurer est une action ADMIN, pas une action tuteur. | Lecture **EXISTE et conforme** via profil owner/public ci-dessus; commande de suspension **ABSENT**, détaillée en Admin. |

## Priorité 3 — Demandes et contre-propositions

Maquettes : `05 — Request a Session & Summary.png`, `05a — Request a Session (Invalid Form).png`, `05b — Request a Session (Slot Conflict).png`, `07 — Tutor Workspace & Requests.png`, `08 — Tutor Request & Counter-Proposal.png`, `09 — My Sessions & Requests.png`, `10 — Request Lifecycle & Conflict.png`, `21 — Counter-Proposal Received.png`, `22 — Request Accepted.png`, `23 — Request Rejected.png`, `24 — Request Expired.png`, `25 — Booking Conflict.png`.

Toutes les opérations ci-dessous : **ABSENT** d’OpenAPI et du runtime (aucun router/module/model de requête). Elles sont des routes proposées par `docs/backend-architecture.md:90-97` et le brief pp. 6–7, pas des endpoints à appeler aujourd’hui.

| Route/méthode cible | Body / réponse attendue d’après les sources | Erreurs métier / rôle | État |
|---|---|---|---|
| `POST /api/session-requests` | Le modèle du brief décrit `tutorProfileId`, `subjectId`, `proposedStart`, `proposedEnd`, `learnerMessage`; le contrat de route ne fixe pas précisément les champs requis ni l’exemple de réponse. Attendu : demande PENDING créée (201), shape à formaliser. | USER learner; tutor actif, matière associée, créneau futur, pas soi-même; 404/422. Le créneau n’est pas réservé. | **ABSENT** |
| `GET /api/session-requests`, `GET /api/session-requests/{id}` | Liste paginée des demandes envoyées/reçues, filtres rôle/statut prévus; détail participant. Schémas complets des items/filtres à préciser. | Participant seulement; filtres statut/rôle; 404 absent ou non-participant. | **ABSENT** |
| `POST /api/session-requests/{id}/accept` | Sans body spécifié; crée atomiquement une séance UPCOMING et passe la demande à ACCEPTED; 201. | Tutor cible; 403 mauvais acteur; 409 mauvais état ou `SLOT_CONFLICT` après revalidation chevauchement/disponibilité. | **ABSENT** |
| `POST /api/session-requests/{id}/reject` | Sans body spécifié; statut REJECTED, 200. | Tutor cible; 403/409 état invalide. | **ABSENT** |
| `POST /api/session-requests/{id}/counter-proposals` | Le brief nomme `counterStart` et `counterEnd`; réponse statut COUNTER_PROPOSED, 200. Format exact du body/réponse à figer. | Tutor cible; intervalle futur, 403/409/422. | **ABSENT** |
| `POST /api/session-requests/{id}/accept-counter-proposal` | Sans body spécifié; revalide disponibilité/conflits, crée séance atomiquement; 201. | Learner d’origine; 403/409 dont `SLOT_CONFLICT`. | **ABSENT** |
| `POST /api/session-requests/{id}/cancel` | Sans body spécifié; annule PENDING ou COUNTER_PROPOSED, 200. | Learner d’origine; 403/409. | **ABSENT** |

Règles confirmées : expiration après 48 h ou dès que le début proposé est passé (la première échéance); historique conservé. Les demandes et contre-propositions ne bloquent aucun créneau. Seulement l’acceptation crée la séance, dans une transaction avec revalidation des chevauchements. (`docs/team-decisions.md:27-32`, `docs/backend-architecture.md:90-97, Domain invariants and transactions`.) L’architecture décrit une expiration par worker; le code actuel n’a ni collection ni worker correspondant.

## Priorité 4 — Séances, annulation et résultat

Maquettes : `09 — My Sessions & Requests.png`, `11 — Session Detail, Cancel & Review.png`, `19 — Tutor Session Outcome Declaration.png`, `26 — Cancel Session.png`, `27 — Session Completed.png`, `28 — Learner Did Not Show Up.png`.

Toutes ces routes sont **ABSENTES** d’OpenAPI/runtime; routes cibles dans `docs/backend-architecture.md:98-102`, règles dans `docs/team-decisions.md:30-35` et brief p. 3, 7.

| Route/méthode cible | Body / réponse | Erreurs métier / rôle | État |
|---|---|---|---|
| `GET /api/sessions`, `GET /api/sessions/{id}` | Liste paginée des propres séances, filtres rôle/statut/date; détail d’une séance. Le shape de réponse détaillé n’est pas fixé dans le catalogue. | Participant; détail aussi pour ADMIN autorisé à des fins admin. 404 hors périmètre. | **ABSENT** |
| `POST /api/sessions/{id}/cancel` | Body `{reason}` nécessaire selon règle métier; le catalogue ne fixe pas la clé/limites de longueur ni shape exacte de réponse. Réponse actualisée attendue. | Un des deux participants; seulement UPCOMING avant l’heure de fin; 403/409/422. Conserve cancelledBy/At/reason et historique. | **ABSENT** |
| `POST /api/sessions/{id}/complete` | Body avec outcome `HELD` ou `NO_SHOW_LEARNER`; détails de validation du corps à spécifier. Réponse séance mise à jour; `completedAt` défini pour HELD. | Tuteur affecté après l’heure de fin; 403/409/422. | **ABSENT** |

## Priorité 5 — Avis

Maquettes : `11 — Session Detail, Cancel & Review.png`, `31 — Submit Tutor Review.png`, `32 — Review Submitted.png`.

| Route/méthode cible | Body / réponse | Erreurs métier / rôle | État |
|---|---|---|---|
| `POST /api/sessions/{id}/reviews` | Le brief fixe rating entier 1–5 et évoque un commentaire; la liste des champs obligatoires, longueur du commentaire et shape réponse ne sont pas spécifiées dans le catalogue de routes. Création 201 + représentation avis à définir. | Learner affecté seulement, séance HELD seulement, un avis; 403/409 doublon ou séance non éligible, 422 note invalide. Agrégats calculés serveur. | **ABSENT** OpenAPI/runtime. |
| `GET /api/tutors/{id}/reviews` | Avis paginés non masqués; schéma d’item à formaliser. | USER authentifié, portée; 404 profil indisponible. | **ABSENT** OpenAPI/runtime. |

Les cartes de recherche et les profils actuels peuvent présenter `averageRating` et `reviewCount`; ces valeurs sont maintenues côté serveur et non modifiables par le client. Sans routes d’avis, l’écran ne peut pas montrer les commentaires ni en publier. Source : `docs/team-decisions.md:40-41`, `docs/backend-architecture.md:104,120`, modèle tuteur cité plus haut.

## Priorité 6 — Notifications in-app

Maquettes : `02 — Learner Home.png`, `02a — Learner Home (Empty States).png`, `12 — Notifications Center.png`.

| Route/méthode cible | Body / réponse | Erreurs métier / rôle | État |
|---|---|---|---|
| `GET /api/notifications?read=&page=&limit=` | Liste paginée de notifications du destinataire et filtre read/unread; schéma exact d’un item/snapshot non fixé. | USER authentifié; ne retourne que les notifications de l’acteur; 401/422. | **ABSENT** OpenAPI/runtime. |
| `PATCH /api/notifications/{id}/read` | Aucun body indiqué; renvoie notification mise à jour (200). | Destinataire seul; 404 absent ou notification d’autrui. | **ABSENT** OpenAPI/runtime. |

Notifications in-app après actions réussies, sans remplacer l’état canonique. Push, email/SMS et chat sont hors V1 (`docs/team-decisions.md:42-43`, architecture `backend-architecture.md:105-106`). Le compteur de la home doit être calculé depuis la liste quand elle existera; aucun endpoint agrégé home/badge n’est défini.

## Priorité 7 — Déclaration d’absence et litiges

Maquettes : `13 — Report & Dispute Details.png`, `29 — Report Tutor Absence.png`, `30 — Dispute Under Review.png`, `33 — Dispute Session Outcome.png`, `34 — Dispute Resolved_ Tutor No-Show.png`, `35 — Dispute Resolved_ No Fault.png`.

| Route/méthode cible | Body / réponse | Erreurs métier / rôle | État |
|---|---|---|---|
| `POST /api/sessions/{id}/disputes` | Ouvre un litige après la fin si le tuteur n’a pas déclaré le résultat, ou conteste HELD dans les 48 h de `completedAt`; session passe DISPUTED. Le motif/champs du body et la représentation litige attendue ne sont pas définis dans les routes catalogue. | Learner affecté; 403/409 état/fenêtre, 422 body. Un signalement ne décide pas de la faute. | **ABSENT** OpenAPI/runtime. |
| Lire son litige (lié à la séance) | L’écran de détail implique un état et contexte du litige; aucune route learner GET dédiée n’est spécifiée. Le `GET /api/sessions/{id}` prévu pourrait exposer cet état, mais son shape n’est pas détaillé. | Participant; 404 hors périmètre. | **ABSENT**; préciser si le détail de séance porte le litige ou si une route dédiée est requise. |

Règles : un seul litige ouvert par séance; seul ADMIN résout en `HELD`, `NO_SHOW_LEARNER`, `NO_SHOW_TUTOR` ou `RESOLVED_NO_FAULT`; identité admin, horodatage et rationale enregistrés. Sources : `docs/team-decisions.md:34-36`, `docs/backend-architecture.md:102,109` et brief p. 3, 7.

## Priorité 8 — Administration

Maquettes : `14 — Admin Dashboard & Disputes.png`, `15 — Admin Tutor Moderation.png`, `18 — Admin Sign In.png`, `36 — Admin Dispute Queue.png`, `37 — Admin Dispute Details & Audit Trail.png`, `38 — Admin Resolve Dispute.png`, `39 — Admin Resolution Confirmation.png`, `40 — Admin Tutor Moderation Details.png`.

L’authentification d’un compte ADMIN utilise déjà `POST /api/auth/login` (public, mêmes identifiants; role renvoyé vient du compte serveur). Elle ne fournit cependant aucun écran ou droit admin par elle-même. Le frontend architecture dit que le dashboard/admin mobile n’est pas supposé dans le périmètre V1 (`docs/frontend-architecture.md:3-5`; décision `docs/team-decisions.md:54-55`). Si ces maquettes sont retenues pour ce client, les opérations ci-dessous sont à construire.

| Route/méthode cible | Body / réponse | Erreurs métier / rôle | État |
|---|---|---|---|
| `GET /api/admin/disputes?status=OPEN|RESOLVED&page=&limit=` | Liste paginée de queue; forme complète de l’item non spécifiée. | ADMIN; non-admin 403. | **ABSENT** OpenAPI/runtime. |
| `GET /api/admin/disputes/{id}` | Détail litige, séance et contexte minimum d’audit; forme à préciser. | ADMIN; 403/404. | **ABSENT** OpenAPI/runtime. |
| `POST /api/admin/disputes/{id}/resolve` | `{resolution,rationale}` selon besoin documenté; valeurs HELD, NO_SHOW_LEARNER, NO_SHOW_TUTOR, RESOLVED_NO_FAULT. 200 et état résolu avec admin/heure enregistrés. | ADMIN; 403, 409 litige déjà résolu/état invalide, 422 valeur/motif invalide. Limites du motif à spécifier. | **ABSENT** OpenAPI/runtime. |
| `POST /api/admin/tutors/{id}/suspend` | Motif requis; 200 profil modéré. Longueur/champs exacts à définir. | ADMIN; 403/404/422. Cache le profil et bloque les nouvelles demandes, sans supprimer l’historique. | **ABSENT** OpenAPI/runtime. |
| `POST /api/admin/tutors/{id}/restore` | Aucun body de motif spécifié; 200 profil restauré seulement si critères de publication satisfaits. | ADMIN; 403/404/422. | **ABSENT** OpenAPI/runtime. |

Le modèle admet déjà le statut `SUSPENDED`, mais cela n’implémente pas la modération : `api/src/modules/tutors/models/tutor-profile.ts:3,31-35`; les tests prouvent surtout que les profils suspendus sont invisibles et que le propriétaire ne peut les republier (`api/test/tutors.test.ts:522-568,679-684`). Aucun module admin/modération n’existe dans `api/src/modules/`.

## Autres écrans et besoins de compte

| Maquettes / besoin | Opération | État OpenAPI / runtime et limite |
|---|---|---|
| `01 — Welcome & Sign In.png`, `01a…`, `01b…` | `POST /api/auth/register`, `POST /api/auth/login` | **EXISTE et conforme**. Inscription accepte `fullName` trim 1–120, email trim/normalisé lowercase max 254, mot de passe 8–128, `universityId` optionnel ObjectId. Réponse user + tokens; 409 email dupliqué, 422 validation/université inexistante ou inactive; login erreurs identiques pour identifiants invalides (401). OpenAPI `api/openapi.yaml:46-158`; schémas réels `api/src/modules/auth/auth.schemas.ts:3-17`; persistance `api/src/modules/auth/models/user.ts:5-10,13-48`; tests `api/test/auth.test.ts:56-186,272-301`. |
| `02`, `02a` home | Pas de route home/agrégat dans le contrat | **EXISTE mais incomplet** : matières et tuteurs peuvent alimenter les raccourcis; liste des prochaines séances et badge notifications attendent les endpoints absents ci-dessus. Pas d’inventer un `/home`. |
| `16 — Password Recovery.png` | Route reset/forgot-password | **ABSENT**, explicitement reportée : aucun mécanisme email/token de récupération ni route dans OpenAPI; documenté `docs/frontend-architecture.md:72-73` et `docs/frontend-api-needs.md:10+`. |
| `17 — Account Settings & Change Password.png` | `GET /api/users/me` lit `{user:{id,fullName,email,role,universityId}}`; aucune route de changement de mot de passe ni édition de compte | Lecture **EXISTE et conforme** OpenAPI `api/openapi.yaml:195-219`, réelle `api/src/modules/users/user.routes.ts:6-10`; changement mot de passe **ABSENT**, aucun contrat proposé trouvé. |
| `18 — Admin Sign In.png` | `POST /api/auth/login` | **EXISTE et conforme** pour l’authentification commune; aucun endpoint admin dédié. La suite nécessite les routes ADMIN du bloc précédent. |

## Besoins transversaux pour la livraison API

| Besoin | Constat OpenAPI vs code / décision à prendre |
|---|---|
| Enveloppe d’erreur et codes | OpenAPI spécifie `{error:{code,message,status,details:[{path,message}]}}` (`api/openapi.yaml:850-876`). Le middleware réel sérialise cette enveloppe, convertit JSON mal formé en 400 et body trop grand en 413 (`api/src/middleware/error-handler.ts:8-49`; `api/src/common/api-error.ts:1-10`). La liste des erreurs communes est une convention documentaire (`docs/backend-architecture.md:41`); les routes nouvelles doivent définir les codes métier stables, notamment `SLOT_CONFLICT`, et ne pas confondre les codes génériques utilisés et ceux seulement cités en exemple dans le brief. |
| Pagination | Les routes paginées existantes renvoient `{items,page,limit,total}`; paramètres page>=1, limit 1–100, défaut 1/20. Implémentation helpers `api/src/common/pagination.ts:1-15`; contrôles réels par schéma par route, ex. recherche `tutor-search.schemas.ts:17-48`. Les routes cible manquantes doivent fixer les paramètres/filtres et appliquer les mêmes bornes. Les listes d’availability/exceptions sont explicitement non paginées. |
| Filtres | Réels: recherche tuteur subjectId/minRating/dayOfWeek/sort; matières et universités pagination; pas de filtre par date réelle ni disponibilité calculée contre exceptions en recherche. Les filtres requests/sessions/notifications/admin sont des propositions de l’architecture, sans code/OpenAPI. |
| Réponse état après mutation | Le brief demande une ressource mise à jour pour les transitions. Le catalogue route cible ne détaille pas tous les DTOs; harmoniser les représentations session/request/dispute/notification et préciser les champs/horodatages avant les écrans Flutter. |
| Données de démo | `api/src/scripts/demo-seed.ts` et `api/test/demo-seed.test.ts` existent; seed repeatable testé. Confirmer par Dan comment lancer le seed local, quelles identités de démo sont disponibles et quelles références (matières, universités, demandes/séances/notifications) sont produites. Les tests ne sont pas un dataset garanti pour un environnement déployé. |
| Sécurité / rôles | Code existant dérive l’identité du Bearer et protège le routeur tutor; futur code doit appliquer rôles et ownership côté serveur. Règles confirmées `docs/backend-architecture.md:120-125`, `docs/team-decisions.md:50`. |
| Administration Flutter | Décision non prise : le journal dit de confirmer si l’interface admin est dans V1, tandis que les maquettes la montrent. À trancher avant de considérer les endpoints admin comme un bloqueur Flutter (`docs/team-decisions.md:54-55`, `docs/frontend-architecture.md:3-5`). |

## Références source principales

- Routeurs réellement montés : `api/src/app.ts:9-13,34-43`; routes auth `api/src/modules/auth/auth.routes.ts:21-24`; users `api/src/modules/users/user.routes.ts:6-10`; universities `api/src/modules/universities/university.routes.ts:4-7`; tutors `api/src/modules/tutors/tutor.routes.ts:24-44`; subjects `api/src/modules/subjects/subject.routes.ts:6-10`.
- OpenAPI : auth `api/openapi.yaml:46-158`; universités `159-193`; user `/me` `195-219`; matières `221-263`; search/profile `265-382`; profil owner `384-497`; availability `499-622`; exceptions `624-761`; publish/unpublish `763-818`; paramètres pagination et enveloppe d’erreur `820-871`.
- Modèles présents : `api/src/modules/auth/models/user.ts`; `api/src/modules/tutors/models/tutor-profile.ts`; `api/src/modules/availability/models/recurring-availability.ts` et `availability-exception.ts`; `api/src/modules/subjects/models/subject.ts`; `api/src/modules/universities/models/university.ts`; session/auth dans `api/src/modules/auth/models/auth-session.ts`. Inventaire de modules : `api/src/modules/README.md` et fichiers réellement présents sous `api/src/modules/`.
- Tests runtime : auth `api/test/auth.test.ts:56-186,224-250,272-384`; découverte/profil/disponibilité `api/test/tutors.test.ts:211-1257`; routes inconnues et enveloppe `api/test/app.test.ts:8-43`; seed `api/test/demo-seed.test.ts`.
- Besoins et règles produit : brief `docs/design.pdf: pp. 1-8`; roadmap `docs/roadmap.md`; décisions `docs/team-decisions.md:5-55`; catalogue cible et invariants `docs/backend-architecture.md:64-111,115-120` et sections « Domain invariants and transactions »; architecture front `docs/frontend-architecture.md:31-46,50-73,80-93`.
