# StudyBuddy

StudyBuddy est une application de tutorat entre pairs pour les étudiants. Un utilisateur peut chercher de l'aide, demander une séance et, s'il le souhaite, publier son propre profil de tuteur.

Le dépôt est un monorepo qui contient l'application Flutter, l'API REST et la documentation du projet.

## État du projet

- L'API de démonstration est hébergée sur Render : [study-buddy-r4pm.onrender.com](https://study-buddy-r4pm.onrender.com).
- Son endpoint de santé est [`/health`](https://study-buddy-r4pm.onrender.com/health). La racine du domaine n'est pas une page Web et peut répondre 404.
- Le client Flutter cible Android et Web. Le portail d'administration est une interface Web distincte des onglets étudiants.
- Les comptes de démonstration ci-dessous sont des propositions. Ils ne sont pas créés automatiquement sur Atlas et leurs mots de passe ne sont pas publiés dans ce dépôt.

## Fonctionnalités

- Inscription, connexion, restauration de session, profil utilisateur et photo de profil.
- Recherche de tuteurs actifs par matière et consultation de leurs disponibilités.
- Création et publication d'un profil tuteur avec matières, créneaux récurrents et exceptions.
- Demandes de séance, acceptation, refus, contre-propositions et annulation.
- Suivi de séances, avis, signalement et résolution de litiges.
- Boîte de notifications dans l'application. Les notifications Android via Firebase Cloud Messaging complètent cette boîte; elles ne la remplacent pas.
- Portail Web administrateur pour les litiges et les actions de modération prises en charge par l'API.

La récupération de mot de passe, la messagerie en temps réel et les paiements ne font pas partie du périmètre actuel.

## Comptes de démonstration à créer

Ces identités sont fictives et inspirées de noms burkinabè. Les adresses utilisent le domaine réservé `example.com`. Inscris chaque personne dans l'application avec son nom, son adresse et un mot de passe choisi pour la démonstration.

| Personne          | Adresse proposée                     | Mot de passe de démonstration | Usage de démonstration                                                                                  |
| ----------------- | ------------------------------------ | ----------------------------- | ------------------------------------------------------------------------------------------------------- |
| Sam Sanfo         | `demo.sam.sanfo@example.com`         | `Demo-sam01@test26`           | Apprenant : chercher un tuteur et envoyer une demande.                                                  |
| Elvis Kaboré      | `demo.elvis.kabore@example.com`      | `Demo-elvis02@test26`         | Compte `USER` avec profil tuteur : publier ses matières et disponibilités, puis répondre à une demande. |
| Aïssata Ouédraogo | `demo.aissata.ouedraogo@example.com` | `Demo-aissa03@test26`         | Compte `USER` avec un second profil tuteur pour comparer les résultats de recherche.                    |
| Mariam Sawadogo   | `demo.mariam.sawadogo@example.com`   | `Demo-marie04@test26`         | Apprenante supplémentaire pour montrer un autre parcours de demande.                                    |

Le rôle API des comptes apprenant et tuteur est `USER`. « Tuteur » désigne un compte `USER` qui possède un profil tuteur, et non un rôle d'inscription distinct. L'inscription publique ne peut jamais créer un administrateur. Les mots de passe des comptes remis à l'enseignant doivent être communiqués séparément et de manière privée.

### Création des comptes sur Atlas

1. Vérifie que l'application utilise bien l'API Render ci-dessus. Depuis `app/`, lance par exemple :

   ```bash
   flutter run --dart-define=API_BASE_URL=https://study-buddy-r4pm.onrender.com
   ```

2. Inscris les comptes avec les adresses proposées, en définissant un mot de passe privé pour chacun. Une adresse déjà utilisée doit être remplacée par une autre adresse de démonstration unique.
3. Avec Elvis et Aïssata, complète le profil tuteur, ajoute des matières et des disponibilités, puis publie leur profil.
4. Avec Sam ou Mariam, recherche les tuteurs et réalise un parcours de demande.
5. Vérifie dans Atlas que les comptes apparaissent dans la base utilisée par l'API Render. Ne crée pas directement les documents utilisateurs dans Atlas : l'API applique le hachage de mot de passe et les règles métier.

Pour publier un profil tuteur, le catalogue de matières doit contenir des matières actives dans Atlas. L'API ne propose pas de route publique pour créer des matières. Si le catalogue est vide, il faut le préparer par une procédure autorisée avant la démonstration.

## Structure du dépôt

```text
api/    API REST Node.js, Express, TypeScript et MongoDB/Mongoose
app/    Application Flutter Android et Web
docs/   Conception, architecture, décisions et roadmap
```

## Technologies

- **Application :** Flutter, Dart, BLoC/Cubit, GoRouter, Dio et stockage sécurisé.
- **Notifications Android :** Firebase Cloud Messaging, en complément des notifications persistées dans MongoDB.
- **API :** Node.js 24, Express 5, TypeScript et Zod.
- **Données :** MongoDB et Mongoose. Les opérations transactionnelles nécessitent un replica set, y compris en développement local.
- **Photos de profil :** Cloudinary, si la configuration du service est fournie.

## Démarrage local

### Prérequis

- Git, Node.js 24 et npm.
- Flutter stable compatible avec le SDK indiqué dans [`app/pubspec.yaml`](app/pubspec.yaml).
- Docker pour la base locale, ou un MongoDB de développement compatible avec les transactions.
- Chrome pour l'application Web ou un émulateur Android avec Google Play pour les notifications FCM.

### 1. Cloner le dépôt

```bash
git clone https://github.com/avatGit/study-buddy.git
cd study-buddy
git checkout dev
```

### 2. Démarrer un MongoDB local avec replica set

À exécuter une seule fois pour créer le conteneur :

```bash
docker run --name studybuddy-mongo -d -p 27017:27017 mongo:8 --replSet rs0 --bind_ip_all
docker exec studybuddy-mongo mongosh --quiet --eval "rs.initiate({_id:'rs0',members:[{_id:0,host:'127.0.0.1:27017'}]})"
```

Pour les démarrages suivants :

```bash
docker start studybuddy-mongo
```

### 3. Configurer l'API

Dans un terminal :

```bash
cd api
npm ci
cp .env.example .env
```

Dans `api/.env`, configure au minimum `MONGODB_URI`, `ACCESS_TOKEN_SECRET` et `CLIENT_ORIGIN`. Utilise la base locale dédiée et un secret aléatoire d'au moins 32 caractères. Ne partage pas et ne committe jamais `.env`.

Tu peux générer un secret local avec Node.js :

```bash
node -e "console.log(require('crypto').randomBytes(32).toString('hex'))"
```

Exemple de paramètres pour le replica set local :

```env
MONGODB_URI=mongodb://127.0.0.1:27017/studybuddy_demo?replicaSet=rs0
CLIENT_ORIGIN=http://localhost:8080
```

Pour créer le catalogue et les données de démo **dans la base locale seulement**, renseigne les six valeurs `DEMO_*_EMAIL` et `DEMO_*_PASSWORD` de `.env` avec des adresses distinctes et des mots de passe locaux, active `DEMO_SEED_ENABLED=true`, puis exécute :

```bash
npm run seed:subjects
npm run seed:demo
npm run dev
```

Le seed local crée un apprenant, un tuteur, un compte administrateur local, un profil tuteur, des sujets et des disponibilités. Les adresses et mots de passe viennent des variables `DEMO_*` de `.env` et ne sont pas imprimés par le script. `npm run seed:demo:reset` supprime les seuls enregistrements de démonstration réservés par le script.

**Important :** les scripts `seed:subjects` et `seed:demo` refusent les bases Atlas et les environnements de production. Ils ne créent donc pas les comptes de démonstration hébergés décrits plus haut. Pour Atlas, utilise les parcours d'inscription et de profil de l'application.

Vérifie que l'API répond sur [`http://localhost:3000/health`](http://localhost:3000/health). Cet endpoint indique la disponibilité du processus; ce n'est pas une interface utilisateur.

### 4. Lancer Flutter

Pour l'application Web locale, définis `CLIENT_ORIGIN=http://localhost:8080` dans `api/.env`, puis depuis un second terminal :

```bash
cd app
flutter pub get
flutter run -d chrome --web-port 8080 --dart-define=API_BASE_URL=http://localhost:3000
```

Pour un émulateur Android utilisant l'API locale :

```bash
cd app
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:3000
```

Pour Android avec l'API déployée, utilise `https://study-buddy-r4pm.onrender.com` comme `API_BASE_URL`. FCM Android nécessite la configuration Firebase cliente présente dans `app/` et un compte de service configuré uniquement côté serveur. Ne mets jamais la clé privée du compte de service dans le dépôt ou l'application.

## Documentation et références

- Contrat des routes : [`api/openapi.yaml`](api/openapi.yaml).
- Architecture API : [`docs/backend-architecture.md`](docs/backend-architecture.md).
- Architecture Flutter : [`docs/frontend-architecture.md`](docs/frontend-architecture.md).
- Décisions d'équipe : [`docs/team-decisions.md`](docs/team-decisions.md).
- Roadmap : [`docs/roadmap.md`](docs/roadmap.md).
- Règles de contribution : [`CONTRIBUTING.md`](CONTRIBUTING.md).
- Maquettes Figma : [StudyBuddy](https://www.figma.com/design/nwMzNt22hpRZhiwHLLD37y/StudyBuddy).

L'API documentée est la source de vérité pour les routes disponibles. Le domaine Render à sa racine n'affiche pas une page produit; utilise `/health` pour vérifier l'API et les écrans Flutter pour les parcours utilisateur.

## Vérifications

Depuis `api/` :

```bash
npm run lint
npm run typecheck
npm run build
npm test
```

Depuis `app/` :

```bash
dart format --output=none --set-exit-if-changed .
flutter analyze --fatal-infos --fatal-warnings
flutter test
```

La CI exécute ces vérifications sur les pull requests et les pushes vers `dev` ou `main`. Les tests automatisés ne remplacent pas la validation FCM sur un appareil Android réel.

## Équipe

| Membre | Contribution principale |
|---|---|
| Dan Kafando | Coordination, architecture et API backend, intégration et déploiement. |
| Marieta Nikiema | Application Flutter, authentification, accueil, recherche et intégration API. |
| Francine Yameogo | Expérience tuteur, conception des interfaces et intégration des parcours associés. |

## Contribution

Créer une branche par tâche et ouvrir une pull request vers `dev`. Ne pas pousser directement sur `main` ou `dev`. Une autre personne de l'équipe doit relire chaque pull request avant fusion. Voir [`CONTRIBUTING.md`](CONTRIBUTING.md) et le modèle [`PULL_REQUEST_TEMPLATE.md`](.github/PULL_REQUEST_TEMPLATE.md).
