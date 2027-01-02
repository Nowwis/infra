# Changelog

Une entrée par changement livré sur `main`. Chaque entrée dit si une **action serveur** est
requise : nouvelle variable `.env`, `make traefik-config`, cron, ou rien.

## Non publié

### Modifications
- Mailpit 1.35.2 (avis GHSA-g83v-5h2j-79m9 et GHSA-hcqq-3p5j-gmg4). **Action serveur** : `git pull`, puis
  `docker compose up -d mailer` (`make deploy` ne recrée pas ce service ; les messages capturés sont perdus).
- Modèle de site : conteneur `nodejs` en Node 24 LTS (`node:24`, Node 22 en fin de vie le 30/04/2027).
  **Action** : aucune sur les serveurs.
- Modèle de site (`templates/site`) : PHP 8.5 (`FROM php:8.5-fpm`) et base locale sur MariaDB 11.8
  (`infra_mariadb_11_3` par défaut pour WordPress : `.env.example`, `wp-config.local.php`, `wordpress.mk`) ;
  contrat `docs/CONTRACT.md` aligné. **Action** : les sites existants gardent leur Dockerfile (version figée dans
  chaque dépôt) ; rien à faire sur les serveurs.

### Ajouts
- Middlewares `security-headers` et `security-headers-idp` aussi en local (`dynamic/local/main.yaml`, HSTS 300 s) :
  sans eux, un label qui les cite rendait le routeur invalide (404). Test `site-template.bats` corrigé (`grep -w`,
  il attrapait `PHP_VERSION_ID`). **Action serveur** : aucune sur la prod ; en local, `make traefik-config` si besoin.
- Service `mariadb` prêt pour la production : `configuration/mariadb_11_8/conf.d/10-infra.cnf` (utf8mb4,
  `utf8mb4_unicode_ci`, `sql_mode` aligné sur MySQL 8.4, paquets 64M, InnoDB modeste, pas de binlog),
  healthcheck, plafond mémoire `MARIADB_MEM_LIMIT` (défaut 3g), phpMyAdmin affiche « MariaDB 11.8 ».
  **Action serveur** : `git pull`, puis `docker compose --profile mariadb up -d mariadb` (ne touche pas
  aux autres services) ; `COMPOSE_PROFILES` peut contenir `mariadb`.
- Override facultatif **`compose.local-noauth.yml`** : sur un hôte `ENV=local`, phpMyAdmin et la page
  d'état Gatus sans basic-auth (`COMPOSE_FILE=compose.yml:compose.local-noauth.yml` dans `.env`).
  `compose.yml` garde les deux basic-auth en dur ; `make check` refuse l'override hors `ENV=local` ou si
  `TRAEFIK_BIND` est vide ou `0.0.0.0:`. **Action serveur** : aucune en prod. Hôte local qui le veut :
  ligne `COMPOSE_FILE` dans `.env`, `make check`, puis `docker compose up -d phpmyadmin` (et `gatus`).
- Profil `glitchtip` : envoi des e-mails par **Brevo (API)** avec `GLITCHTIP_EMAIL_BACKEND` et
  `GLITCHTIP_BREVO_API_KEY`, ou par SMTP avec `GLITCHTIP_EMAIL_URL` ; `make check` refuse un mode incomplet
  ou deux modes à la fois, et exige `GLITCHTIP_FROM_EMAIL` dès qu'un envoi réel est configuré. Le défaut
  ne change pas (e-mails écrits dans le journal). **Action serveur** (hôte GlitchTip seulement) : variables
  `.env`, `make deploy` puis `docker compose up -d glitchtip`.

### Ajouts
- Profil optionnel **`glitchtip`** : GlitchTip 7.0.1 (suivi des erreurs compatible avec les SDK
  Sentry et l'API Sentry `/api/0` en lecture) et sa base Postgres 18 dédiée, sur un réseau interne.
  `make check` exige `GLITCHTIP_DOMAIN`, `GLITCHTIP_SECRET_KEY` (32 caractères) et
  `GLITCHTIP_DB_PASSWORD` quand le profil est actif. **Action serveur** (hôte qui l'héberge
  seulement) : DNS du sous-domaine, variables `.env`, `glitchtip` dans `COMPOSE_PROFILES`, `make up`,
  `createsuperuser` (docs/COMMANDS.md).

### Sécurité
- HSTS au palier 2 : `stsSeconds` passe de 300 à **31536000** (un an) dans `security-headers` et
  `security-headers-idp` (`dynamic/prod/main.yaml`), après deux mois sans incident au palier 1.
  `includeSubDomains` et `preload` restent désactivés. **Action serveur** : `git pull` (configuration
  dynamique, rechargée à chaud par Traefik).
- `templates/site` : `expose_php = Off` dans `90-extra-config.ini`, l'en-tête `X-Powered-By: PHP/x.y.z`
  n'est plus envoyé. **Action serveur** : aucune ici ; chaque site reprend le fichier commun (alignement
  des copies) puis `make ENV=prod deploy`.
- `templates/site` : `make deploy` recrée `php` et `worker` (s'ils existent) en plus de nginx. Les `.ini` sont
  montés fichier par fichier : un `git pull` ou un rsync remplace le fichier et le conteneur gardait l'ancien, si
  bien qu'aucun changement d'ini ne s'appliquait en prod sans recréation manuelle. **Action serveur** : aucune ;
  effet au prochain déploiement de chaque site.
- Traefik passe en **v3.8** (`traefik:v3.8`) : la 3.7 n'a plus de correctifs depuis le 2026-11-23, et la
  3.7.19 est touchée par GHSA-3rh5-223h-cpwr (high, épuisement mémoire du middleware Compress sans
  authentification), GHSA-42x2-976f-ph52 et GHSA-9657-c2gv-wjpj (medium). Changements cassants de la 3.8 sans
  effet ici (fournisseurs Kubernetes, `peerCertURI` non utilisé) ; `basicAuth` refuse désormais les mots de passe
  de plus de 1024 octets. **Action serveur** : `git pull`, puis `docker compose pull reverse-proxy &&
  docker compose up -d --no-deps reverse-proxy`.

### Modifié
- `templates/site` (type `prestashop`) : `clean-cache` vide `var/cache/dev` **et** `var/cache/prod`
  (PrestaShop choisit son dossier de cache selon `_PS_MODE_DEV_`, pas selon `ENV` : avec
  `ENV=dev` et `_PS_MODE_DEV_` à `false`, le cache servi n'était pas vidé). Les dossiers et leurs
  `.gitkeep` / `index.php` restent. Tests : `tests/site-template.bats`. **Action serveur** : aucune ;
  un site qui surchargeait `clean-cache` pour cette raison peut retirer sa surcharge.
- `templates/site` : points d'extension du projet (args de l'image PHP `ENABLE_WKHTMLTOPDF`,
  `ENABLE_PCOV`, `EXTRA_APT_PACKAGES`, `EXTRA_PECL_EXTENSIONS` ; ini `95-project.ini` ; règles nginx
  `/etc/nginx/project.d/*.conf` ; `PROJECT_OVERRIDES` dans `project.mk`), nouveau type `php`, `soap`
  dans l'image, `display_errors = Off`, Symfony limité à `index.php` et mode maintenance
  (`var/maintenance.flag`), fichiers d'outillage refusés à la racine web, `deploy` recrée nginx,
  `init-dev` suit `ENV`, `.docker/docker-compose.override.yml` local non versionné. **Action
  serveur** : aucune ; un site migré reprend les fichiers communs puis `make ENV=prod deploy`.
- `templates/site` : `docker-compose.prod.yml` sert aussi un environnement de développement sur
  le même hôte (second dossier, `.docker/.env` propre). Basic auth optionnelle par
  `TRAEFIK_AUTH_USERS` (vide = aucun middleware), alias redirigés par `TRAEFIK_ALIAS_RULE` (à la
  place de `www.` seul ; le Makefile ajoute `docker-compose.prod.www.yml` quand l'un des deux est
  posé). Le workflow `.github/workflows/deploy.yml` (runner sur le serveur, `git reset`) est retiré :
  le déploiement est ajouté par l'outil de l'hôte, le README décrit ce qu'il attend. Tests :
  `tests/site-template.bats`. **Action serveur** : aucune (les sites existants ne sont pas touchés).
- MySQL passe en **8.4 LTS** (`mysql:8.4`, testé en 8.4.13) : la 8.0 est en fin de vie. Mise à
  niveau en place au premier démarrage, **sans retour arrière en place**. Le conteneur garde son nom
  `infra_mysql_8_0` et ses chemins `datas/mysql_8_0/` (contrat des applications). `make check` refuse
  un changement de série non confirmé (`MYSQL_UPGRADE_CONFIRMED=1`) et toute descente de série ;
  `restore-test.sh` restaure par défaut sur `mysql:8.4`. **Action serveur** : procédure complète
  `docs/RUNBOOK-deploy.md` §4 (comptes `mysql_native_password`, dump, copie à froid, montée) ;
  `make deploy` s'arrête sur le contrôle MySQL tant que l'hôte n'est pas monté, c'est voulu.
- `make deploy` s'arrête si `make check` échoue (il recréait quand même le reverse proxy) et met à
  jour `gatus` quand le profil est actif. `make check` lit le `.env` désigné par `INFRA_ENV_FILE` aussi
  pour `docker compose config`. **Action serveur** : aucune.
- Traefik passe en **v3.7** (`traefik:v3.7`) : la 2.11 n'a plus de correctifs de sécurité depuis le
  2026-09-07. `aliasHeadersStrategy: delete` sur `web` et `websecure` (en-têtes imitant un autre en-tête,
  lus comme tel par PHP/nginx). **Action serveur** : `git pull`, puis `docker compose pull reverse-proxy
  && docker compose up -d --no-deps reverse-proxy`. Côté applications : plus de `Host(`a`, `b`)` à plusieurs
  arguments, à réécrire dans les applications avant la montée.

### Sécurité
- Traefik refuse en **403** tout chemin caché (`/.git/`, `/.env`, `/.docker/`…) sauf `/.well-known/`,
  pour tous les hôtes et dans les deux ENV (`dynamic/<ENV>/deny-dotfiles.yaml`, routeur prioritaire
  sans `Host`). Le modèle de site refuse les mêmes chemins dans ses quatre configs nginx (premier bloc
  regex, `/.well-known/` servi). Tests : `tests/traefik-dynamic.bats`, `tests/site-template.bats`.
  **Action serveur** : `git pull` (rechargé à chaud, aucune recréation), puis supprimer tout fichier
  d'hôte `dynamic/<ENV>/99-host*.yaml` qui ne faisait que cela (redondant : tant qu'il reste, un
  routeur ou un middleware homonyme est ignoré par Traefik avec un avertissement « already configured,
  skipping », la protection ne s'interrompt pas).
  Contrôle : `curl -I https://<domaine>/.git/HEAD` → 403, la page d'accueil inchangée.
- phpMyAdmin passe sur l'image officielle `phpmyadmin:5.2` (PHP 8.3.36, correctif PHP2Shell) ;
  `phpmyadmin/phpmyadmin` n'est plus mise à jour. **Action serveur** : `git pull`, puis
  `docker compose pull phpmyadmin && docker compose up -d --no-deps phpmyadmin`.

### Ajouté
- `templates/site/` : modèle de site branché sur le socle, un seul jeu de fichiers pour
  Symfony, WordPress, PrestaShop 9 et HTML statique (`PROJECT_TYPE`, services par
  `COMPOSE_PROFILES`), prod avec alias `www` optionnel (domaine racine seulement), workflow de
  déploiement par runner self-hosted. WordPress : `wp-config.local.php` lu dans l'environnement
  (`WP_ENVIRONMENT_TYPE=local`, `WP_DEBUG_LOG`, `DISABLE_WP_CRON` optionnel), msmtp et wp-cli dans
  l'image PHP, `mail()` vers Mailpit en local seulement, cibles `db-pull`, `files-pull` et
  `cache-purge` paramétrées (`REMOTE`, `REMOTE_PROD`, `PROD_URL`, `LOCAL_URL`, préfixe des tables),
  repli nginx sur `index.php` pour `wp-sitemap.xml` et `robots.txt`. Conteneur nodejs déclaré
  sain seulement après son installation de démarrage (marqueur posé en fin d'installation). Validé
  par une installation réelle de chaque type ; 22 tests bats (`tests/site-template.bats`). Action serveur : aucune.
- **Surveillance Gatus** (profil optionnel `gatus`, `infra_gatus`, `twinproduction/gatus:v5.37.0`) :
  config fournie par l'hôte hors du dépôt (`GATUS_CONFIG_DIR`, montée en lecture seule), exemple neutre
  dans `configuration/gatus/example/`, alertes Telegram, page d'état derrière `gatus-auth`. `make check`
  valide variables, dossier et config (chargée par l'image) quand le profil est actif ; 15 tests bats de
  plus. `.env.example` : `COMPOSE_PROFILES`, `GATUS_*`, `TRAEFIK_GATUS_USERS`. **Action serveur** : rien
  sur les hôtes qui n'activent pas le profil ; sinon dossier de config, variables `.env`, puis `make up`.
- Socle complet : `compose.yml` (Traefik 2.11, MySQL 8.0, MariaDB 11.3 sous profil, phpMyAdmin,
  Mailpit), `.env.example` exhaustif, `Makefile` (`networks`, `certs`, `check`, `up`, `down`,
  `ps`, `logs`, `traefik-config`, `deploy`, `test`).
- `bin/infra-check` : vérification pré-déploiement, 16 tests bats.
- Configuration Traefik statique `local`/`prod`, dynamique en dossier, middlewares
  `security-headers` et `security-headers-idp` en opt-in.
- `configuration/traefik2/rotate-logs.sh` : rotation du journal d'accès sans logrotate.
- `ops/backup-check` : contrôle hebdomadaire de restauration, unité systemd templatée, canaux
  d'alerte e-mail (API ou SMTP), webhook, commande locale.
- `ops/sync-db-names.sh` : renommage de bases par dump/reload.
- Documentation : README, ARCHITECTURE, COMMANDS, CONTRACT, RUNBOOK-deploy, RUNBOOK-incident,
  RUNBOOK-backup-restore, SECURITY, HOSTS (gabarit), DECISIONS.

### Action serveur requise à la première installation depuis ce dépôt
- `.env` : toutes les variables de `.env.example`, dont `TRAEFIK_PHPMYADMIN_USERS` (nouvelle,
  obligatoire) et `TRAEFIK_BIND`.
- `make networks` si les réseaux n'existent pas.
- Le dossier `configuration/traefik2/config/dynamic/<ENV>/` remplace tout ancien fichier
  `dynamic_conf.<ENV>.yaml` : `make traefik-config` après le premier `git pull`.
- Les unités `restore-check@` remplacent d'anciennes unités au nom différent : désactiver les
  anciennes, poser les nouvelles, recopier la configuration dans `backup.env.<hote>`.
