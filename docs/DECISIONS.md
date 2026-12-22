# Décisions

Une entrée par arbitrage : date, décision, raison, ce que ça exclut. Les entrées antérieures à
la création de ce dépôt résument ce qui a été appris sur une version précédente du socle.

## Avant ce dépôt — ce qui a été appris

**Config dynamique montée en dossier, jamais en fichier.** Un bind mount de fichier garde
l'inode d'origine ; `git pull` écrit par renommage ; le conteneur lit un fichier périmé, les
middlewares disparaissent, tous les sites tombent en 404. Vécu, corrigé, documenté dans
`ARCHITECTURE.md` §2 et vérifié par `bin/infra-check`.

**phpMyAdmin derrière son propre basic-auth, échec fermé.** Il a été publié un temps sans
middleware, protégé par le seul login SQL. Décision : variable dédiée, obligatoire, vide = 404.

**En-têtes de sécurité en opt-in, pas sur l'entrypoint.** Un hôte héberge des sites aux besoins
contradictoires ; un en-tête global en casse au moins un.

**Deux moteurs, pas un.** Une application dont la production tourne en MariaDB doit se tester
sur MariaDB. Le second moteur est un profil, pas un service permanent.

**`$$` dans les hash.** Un hash bcrypt collé tel quel dans `.env` est tronqué en silence par
Compose. Plus personne ne se connecte, et le journal ne dit rien.

**Un tunnel public devant Traefik expose tout.** Un service d'exposition (type Funnel) placé
devant le reverse proxy d'un hôte `local` a rendu joignables depuis Internet tableau de bord,
phpMyAdmin et capteur de mails, via le seul en-tête `Host`. Règle : jamais.

## 2026-10 — Nouveau dépôt, historique neuf, contenu neutre

**Décision.** Recréer le dépôt du socle sans reprendre l'historique précédent, et n'y écrire
aucun nom de projet, d'hôte, de personne ni de ticket. Vocation : public.

**Pourquoi.** L'ancien dépôt mélangeait le socle, l'exploitation des serveurs et l'outillage
d'un poste de développement (hooks d'un assistant de code, console, tests) ; ses commits et
commentaires citaient des clients et des machines. Trier l'historique aurait coûté plus que de
repartir d'un contenu relu ligne à ligne.

**Ce que ça exclut.** Tout ce qui est propre à un poste ou à une personne : hooks, console
d'observation, scripts de session. Ils vivent dans un dépôt privé d'outillage. L'inventaire des
hôtes réels vit hors de ce dépôt (`HOSTS.md` n'est qu'un gabarit).

## 2026-10 — `make check` obligatoire et appelé par `up`, `traefik-config`, `deploy`

**Décision.** Aucune cible qui touche aux conteneurs ne s'exécute sans `bin/infra-check`.

**Pourquoi.** Les trois pannes connues du socle étaient des erreurs de déploiement détectables
avant de démarrer : variable vide, `$` non doublé, dossier dynamique absent.

**Ce que ça exclut.** `docker compose up -d` lancé à la main reste possible ; il n'est pas
documenté comme chemin normal.

## 2026-10 — Le clone vit en `~/infra` sur tout hôte

**Décision.** Chemin unique pour les unités systemd, le cron et les runbooks.

**Pourquoi.** L'ancien socle vivait à deux chemins différents selon la machine ; chaque script
ou unité ne marchait que sur l'une des deux.

## 2026-10 — `ENV` désigne le type d'hôte, pas l'environnement applicatif

**Décision.** `local` ou `prod`, rien d'autre. Un serveur `prod` héberge aussi des stacks de
recette ; la séparation se fait par les applications (préfixes de base, sous-domaines).

**Ce que ça exclut.** Un `ENV=staging` du socle : il n'y a pas de troisième jeu de config
Traefik qui le justifierait.

## 2026-10 — Journal d'accès en prod, rotation sans logrotate

**Décision.** JSON, en-têtes utiles conservés, rotation par un script `sh` et un cron de
l'utilisateur, `SIGUSR1` pour rouvrir.

**Pourquoi.** Tracer l'origine du trafic derrière un CDN ; certains hôtes n'ont ni `logrotate`
ni `sudo`.

## 2026-10 — MySQL hors du réseau `traefik`, niveau de log `INFO`

**Décision.** Le moteur SQL n'a rien à faire sur le réseau que Traefik route ; `DEBUG` en prod
remplit le disque et expose des détails inutiles.

## 2026-10-21 — Version PHP figée dans le dépôt, jamais dans `.docker/.env`

**Décision.** La version PHP s'écrit une seule fois, dans le `FROM` du Dockerfile PHP
(`FROM php:8.4-fpm`). Pas de `PHP_VERSION` dans `.docker/.env`, ni en argument de build, ni
dans le tag d'image. Le déploiement reconstruit avec `--pull` (script de déploiement)
pour suivre les correctifs de la branche.

**Pourquoi.** `.docker/.env` n'est pas synchronisé par le déploiement : une version qui y vit
ne peut pas changer en même temps que le code. Avant le merge, le serveur vise un dossier ou
une image qui n'existe pas encore ; après, l'ancien a été supprimé par `rsync --delete`. Dans
les deux cas, intervention manuelle en prod, serveur par serveur. La version fait partie du
code (les corrections de compatibilité vont avec elle) : elle doit être relue, testée par la
CI et annulable par un revert. Une variable par hôte est enfin la cause des écarts constatés
entre local, dev et prod lors de PHP2Shell (CVE-2026-109618/109619).

**Ce que ça exclut.** Faire tourner un environnement sur une autre version sans commit : on
passe par une branche déployée sur `develop`.

## 2026-10-22 — phpMyAdmin : image officielle `phpmyadmin:5.2`

**Décision.** L'image Docker officielle (`phpmyadmin`, dépôt library) remplace `phpmyadmin/phpmyadmin`.

**Pourquoi.** `phpmyadmin/phpmyadmin` n'a pas bougé depuis le 2025-10-08 (PHP 8.3.26) ; l'image officielle a
été reconstruite le 2026-10-22 avec PHP 8.3.36 (correctif PHP2Shell). Même phpMyAdmin (5.2.3), mêmes
variables `PMA_*`. Branche `5.2` figée, correctifs suivis par `docker compose pull`.

## 2026-10-22 — Traefik v3.7

**Décision.** Image `traefik:v3.7` (branche supportée), syntaxe de règles v3 par défaut, sans
`core.defaultRuleSyntax: v2`. `aliasHeadersStrategy: delete` sur les points d'entrée publics. Encodage des
caractères du chemin laissé aux valeurs par défaut (tout autorisé) pour ne rien casser côté WordPress /
PrestaShop ; à resserrer application par application si besoin.

**Pourquoi.** La 2.11 n'a plus de correctifs depuis le 2026-09-07. Inventaire des routeurs des hôtes avant
la montée : une seule règle en syntaxe v2, aucun HostRegexp, Headers(), ipWhiteList ni option d'en-têtes
retirée. Test sur un hôte local : mêmes codes HTTP qu'en 2.11.60 sur tous les routeurs.

**Ce que ça exclut.** Toute nouvelle règle `Host(`a`, `b`)` : écrire `Host(`a`) || Host(`b`)`.

## 2026-11-25 — Traefik v3.8

**Décision.** Image `traefik:v3.8`, même configuration qu'en 3.7.

**Pourquoi.** Fin de vie de la 3.7 le 2026-11-23 ; trois avis de sécurité sur la 3.7.19 (un high). Guide de
migration lu : changements cassants limités aux fournisseurs Kubernetes, à `peerCertURI` (non utilisé), aux mots
de passe `basicAuth` de plus de 1024 octets et à la résolution des segments `..;x`. Test sur un hôte local :
mêmes codes HTTP qu'en 3.7.19 sur les 39 routeurs.

## 2026-10-23 — Surveillance externe : Gatus en profil, config fournie par l'hôte

**Décision.** Gatus (`twinproduction/gatus:v5.37.0`), service `gatus` sous le profil `gatus`. La config
(ce que l'hôte surveille) n'est pas versionnée ici : elle vit hors du dépôt, dans le dossier
`GATUS_CONFIG_DIR` fourni par l'hôte (chemin absolu, monté en lecture seule sur `/config`, rechargé à
chaud). Historique en sqlite dans `datas/gatus/`, alertes Telegram (3 échecs de suite, retour à la
normale notifié), page d'état derrière un basic-auth dédié qui échoue fermé. Le dépôt ne livre qu'un
exemple neutre, `configuration/gatus/example/config.yaml`.

**Pourquoi.** Gratuit, configuration en fichiers, une seule image sans base externe, alerte Telegram
native. La liste surveillée nomme des domaines et des hôtes réels : elle n'a pas sa place dans un dépôt
public, d'où un dossier par hôte, hors du checkout. Un hôte ne surveille pas sa propre machine : une
panne de l'hôte emporterait l'alerte avec elle.

**Limites assumées.** Gatus ne détecte pas la SUPPRESSION d'un fichier de config : redémarrer le
conteneur dans ce cas. La config de chaque hôte n'est relue par aucune PR de ce dépôt : `make check`
la fait au moins charger par l'image avant chaque déploiement.

**Ce que ça exclut.** Un service SaaS de supervision ; une config Gatus dans le checkout (`make check`
refuse un `GATUS_CONFIG_DIR` relatif ou situé dans le dépôt) ; toute alerte qui ne passe pas par
`make check` (jeton Telegram vide = Gatus muet sans erreur ; config invalide = Gatus s'arrête au
rechargement). `make deploy` s'arrête désormais si `make check` échoue (il continuait).

## 2026-10-23 — MySQL 8.4 LTS, conteneur et chemins inchangés

**Décision.** Image `mysql:8.4` (branche LTS, correctifs seulement), montée en place depuis 8.0.
Le conteneur reste `infra_mysql_8_0`, les chemins `datas/mysql_8_0/` et `configuration/mysql_8_0/`
aussi. `make check` compare la série en service à celle de `compose.yml`.

**Pourquoi.** La 8.0 est en fin de vie. 8.0.37 et plus → 8.4 est un chemin de mise à niveau en place
supporté. Inventaire des hôtes avant la montée : tous les comptes en `caching_sha2_password`, aucune
option retirée en 8.4 dans la config ni dans la commande (conf.d vide), aucun nom de table ou de
colonne devenu réservé (`MANUAL`, `PARALLEL`, `QUALIFY`, `TABLESAMPLE`), aucune clé étrangère sur
une clé non unique, ni routine, trigger ou événement. Test sur un hôte local : mise à niveau sans
erreur, `CHECK TABLE` OK sur toutes les tables, applications et phpMyAdmin identiques, dumps 8.4
restaurés en 8.4 comme en 8.0.

**Ce que ça exclut.** Tout retour à 8.0 par simple changement d'image : la 8.0 refuse de démarrer
sur des données passées en 8.4 ; le retour passe par un dump (`docs/RUNBOOK-deploy.md` §4). Tout
nouveau compte en `mysql_native_password` (désactivé par défaut en 8.4). Renommer le conteneur
avec la version : c'est l'hôte de base de toutes les applications ; un nom neutre se fera par une
migration à part, avec un alias réseau le temps que les applications suivent.

**Défauts qui changent sans action** (rien n'est surchargé ici) : `innodb_io_capacity` 200 → 10000,
`innodb_flush_method` → `O_DIRECT`, `innodb_adaptive_hash_index` et `innodb_change_buffering`
désactivés, `innodb_log_buffer_size` 64 Mio, `restrict_fk_on_non_standard_key=ON` (une migration qui
créerait une clé étrangère sur un index non unique échoue désormais).

## 2026-10-24 — Chemins cachés refusés par Traefik, pour tous les hôtes

**Décision.** Un routeur fichier `deny-dotfiles`, identique en `local` et en `prod`, répond 403 à
tout chemin qui commence par un point, sauf `/.well-known/` : règle
`PathRegexp(`^/\.`) && !PathPrefix(`/.well-known/`)`, priorité 100000, middleware `deny-all`
(`ipAllowList` sur `127.0.0.1/32`), service `noop@internal`, `websecure` seul, `tls: {}`. Le modèle
de site refuse les mêmes chemins dans ses quatre configs nginx, en premier bloc regex.

**Pourquoi.** Des applications publient la racine de leur dépôt comme racine web (CMS installés à la
racine, sites statiques sans `public/`) : leur `.env` de compose et leur dossier `.git` étaient
téléchargeables. Le correctif applicatif (règle nginx/apache, racine `public/`) est indispensable
mais dépend de chaque dépôt ; la règle au proxy couvre tout ce qui est derrière lui, tout de suite,
y compris une application qui oublie ou casse la sienne. Pas d'opt-in comme pour les en-têtes de
sécurité : aucun site légitime ne sert `/.git/` ni `/.env`, et un oubli d'opt-in est exactement la
faille à fermer.

**Ce que ça exclut.** Servir un chemin caché autre que `/.well-known/` (le faire par un routeur
d'hôte plus prioritaire, limité à un `Host` et un chemin). Un `/.well-known` sans barre finale est
refusé (aucun usage connu). Ne couvre ni les fichiers sensibles sans point en tête ni le trafic qui
contourne Traefik : d'où la règle applicative maintenue en parallèle.

## 2026-10-30 — Modèle de site : points d'extension du projet, type `php`, défauts plus sûrs

**Décision.** Les fichiers communs du modèle restent identiques dans chaque dépôt ; tout ce qui est propre
à un projet passe par ses fichiers facultatifs (`docker-compose[.prod].project.yml`, `make/project.mk`,
`.docker/project/`). Ils peuvent désormais : compléter l'image PHP par `build.args` (`ENABLE_WKHTMLTOPDF`,
`ENABLE_PCOV`, `EXTRA_APT_PACKAGES`, `EXTRA_PECL_EXTENSIONS`), ajouter un ini (`95-project.ini`), ajouter
des règles nginx (`/etc/nginx/project.d/*.conf`, inclus dans chaque bloc `server`), remplacer une cible
`make` (`PROJECT_OVERRIDES`). Nouveau type `php` (PHP natif, racine = racine du projet). Défauts : `soap`
dans l'image, `display_errors = Off`, `log_errors = On`, `max_input_vars = 10000` ; Symfony n'exécute que
`index.php` et répond 503 quand `var/maintenance.flag` existe ; les types servis depuis la racine du
projet refusent les fichiers d'outillage (`/deploy/`, `Makefile`, `composer.*`, `*.md`) ; `deploy` recrée
nginx ; `.docker/docker-compose.override.yml` (non versionné) est chargé en local seulement.

**Pourquoi.** La migration de plusieurs sites vers le modèle a montré des besoins réels (génération PDF,
broker, imagick, envois plus gros, règles nginx héritées, cibles `make` différentes) que la seule
alternative — modifier la copie des fichiers communs — rendait impossibles à mettre à jour. Les args de
build sont versionnés avec le projet, comme la version PHP : `.docker/.env` n'est pas synchronisé au
déploiement. Une config nginx changée seule n'était pas appliquée par `up --build` (générée au démarrage
depuis un fichier monté) ; un `make test` en `ENV=test` vidait la base de dev (`init-dev` sans `--env`).

**Ce que ça exclut.** Une recette du type redéfinie dans `project.mk` sans être listée dans
`PROJECT_OVERRIDES` (make garde la dernière lue, celle du type, avec une alerte). Une règle nginx du projet
qui contredit le refus des chemins cachés (placée après lui). Des args d'image dans `.docker/.env`.

## 2026-12-22 — Hôte local : phpMyAdmin et Gatus sans basic-auth, sur demande

**Décision.** Un override `compose.local-noauth.yml`, chargé par `COMPOSE_FILE` dans le `.env` de l'hôte,
vide la liste de middlewares des routeurs `phpmyadmin` et `gatus`. `compose.yml` ne change pas : les deux
basic-auth y restent en dur, en échec fermé. `make check` refuse l'override hors `ENV=local` et sur un
Traefik qui écoute sur toutes les interfaces (`TRAEFIK_BIND` vide ou `0.0.0.0:`) ; avec lui, les hash
`TRAEFIK_PHPMYADMIN_USERS` et `TRAEFIK_GATUS_USERS` ne sont plus exigés.

**Pourquoi.** Sur une machine de développement qui n'écoute que sur la boucle locale ou un VPN, le
basic-auth ajoute une saisie sans protéger grand-chose de plus : l'écran de connexion SQL de phpMyAdmin
reste. Une variable de middleware (le modèle de Mailpit) aurait rendu l'ouverture possible sur un serveur
par une simple ligne vide dans `.env` ; un fichier nommé, à charger explicitement et refusé en prod, ne
l'est pas.

**Ce que ça exclut.** L'override sur un hôte `prod`, et sur un hôte local joignable sur toutes ses
interfaces. Un tunnel public devant un Traefik local reste interdit (avant ce dépôt) : avec l'override, il
ouvrirait phpMyAdmin à Internet.

## À trancher

- ~~Licence~~ : MIT, tranché le 2026-10-07.
- **Production des sauvegardes** : le socle fournit le contrôle, pas la sauvegarde. Décider si
  l'outillage de sauvegarde (dump chiffré, rotation, hors site) entre dans ce dépôt sous `ops/`
  ou reste séparé.
- **Mailpit en prod** : utile aux stacks de recette, inutile et trompeur pour une stack prod
  branchée dessus par erreur. Le garder derrière basic-auth, ou le réserver aux hôtes `local`.
