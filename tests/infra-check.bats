#!/usr/bin/env bats
# bin/infra-check — tout est fichier : aucun docker (INFRA_SKIP_DOCKER=1).
# Exception : les tests « mysql : » posent un faux `docker` dans le PATH (mysql_stub).

setup() {
  export ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  export SANDBOX="$(mktemp -d "${BATS_TMPDIR:-/tmp}/infra.XXXXXX")"
  export INFRA_ROOT="$SANDBOX/infra"
  export INFRA_ENV_FILE="$INFRA_ROOT/.env"
  export INFRA_SKIP_DOCKER=1
  mkdir -p "$INFRA_ROOT/configuration/traefik2/config/dynamic/local" \
           "$INFRA_ROOT/configuration/traefik2/config/dynamic/prod" \
           "$INFRA_ROOT/configuration/traefik2/certs"
  cp "$ROOT/configuration/traefik2/config/traefik.local.yaml" "$ROOT/configuration/traefik2/config/traefik.prod.yaml" "$INFRA_ROOT/configuration/traefik2/config/"
  cp "$ROOT/configuration/traefik2/config/dynamic/local/main.yaml" "$INFRA_ROOT/configuration/traefik2/config/dynamic/local/"
  cp "$ROOT/configuration/traefik2/config/dynamic/prod/main.yaml" "$INFRA_ROOT/configuration/traefik2/config/dynamic/prod/"
  touch "$INFRA_ROOT/configuration/traefik2/certs/docker.localhost.pem" "$INFRA_ROOT/configuration/traefik2/certs/docker.localhost-key.pem"
  # Dossier de config gatus fourni par l'hôte : HORS du checkout, rempli avec l'exemple versionné.
  export GATUS_DIR="$SANDBOX/gatus-config"
  mkdir -p "$GATUS_DIR"
  cp "$ROOT/configuration/gatus/example/config.yaml" "$GATUS_DIR/"
  unset PROFILES COMPOSE_PROFILES COMPOSE_FILE
  PATH="$ROOT/bin:$PATH"
}
teardown() { rm -rf "$SANDBOX"; }

env_local() {
  cat > "$INFRA_ENV_FILE" <<'EOF'
ENV=local
TRAEFIK_DASHBOARD_INSECURE=true
TRAEFIK_MONITORING_MIDDLEWARE=
TRAEFIK_DASHBOARD_USERS=admin:{SHA}abc=
TRAEFIK_ENTRYPOINT=websecure
TRAEFIK_CERTRESOLVER=
TRAEFIK_BIND=127.0.0.1:
LETSENCRYPT_EMAIL=you@example.com
MYSQL_ROOT_PASSWORD=s3cret
TRAEFIK_MAILPIT_MIDDLEWARE=
TRAEFIK_MAILPIT_USERS=
TRAEFIK_PHPMYADMIN_USERS=admin:$$2y$$05$$abcdef
MONITORING_DOMAIN=monitoring.docker.test
PMA_DOMAIN=phpmyadmin.docker.test
MAILPIT_DOMAIN=mailer.docker.test
EOF
}
env_prod() {
  cat > "$INFRA_ENV_FILE" <<'EOF'
ENV=prod
TRAEFIK_DASHBOARD_INSECURE=false
TRAEFIK_MONITORING_MIDDLEWARE=auth
TRAEFIK_DASHBOARD_USERS=admin:{SHA}abc=
TRAEFIK_ENTRYPOINT=websecure
TRAEFIK_CERTRESOLVER=le
TRAEFIK_BIND=
LETSENCRYPT_EMAIL=ops@example.org
MYSQL_ROOT_PASSWORD=s3cret
TRAEFIK_MAILPIT_MIDDLEWARE=mailpit-auth
TRAEFIK_MAILPIT_USERS=admin:{SHA}abc=
TRAEFIK_PHPMYADMIN_USERS=admin:$$2y$$05$$abcdef
MONITORING_DOMAIN=monitoring.example.org
PMA_DOMAIN=pma.example.org
MAILPIT_DOMAIN=mail.example.org
EOF
}

# Active le profil gatus avec toutes ses variables.
gatus_on() {
  cat >> "$INFRA_ENV_FILE" <<EOF
COMPOSE_PROFILES=mariadb,gatus
GATUS_CONFIG_DIR=$GATUS_DIR
GATUS_DOMAIN=status.docker.test
TRAEFIK_GATUS_USERS=admin:\$\$2y\$\$05\$\$abcdef
GATUS_TELEGRAM_TOKEN=123:abc
GATUS_TELEGRAM_CHAT_ID=42
EOF
}
set_var() { sed -i "s|^$1=.*|$1=$2|" "$INFRA_ENV_FILE"; }

@test "sans .env : échec explicite" {
  run infra-check
  [ "$status" -eq 1 ]
  [[ "$output" == *".env absent"* ]]
}

@test "local complet : OK" {
  env_local
  run infra-check
  [ "$status" -eq 0 ]
  [[ "$output" == *"infra-check : OK (local)"* ]]
}

@test "prod complet : OK" {
  env_prod
  run infra-check
  [ "$status" -eq 0 ]
  [[ "$output" == *"OK (prod)"* ]]
}

@test "ENV inconnu : échec" {
  env_local; sed -i 's/^ENV=local/ENV=staging/' "$INFRA_ENV_FILE"
  run infra-check
  [ "$status" -eq 1 ]
  [[ "$output" == *"ENV doit valoir"* ]]
}

@test "TRAEFIK_PHPMYADMIN_USERS vide : échec (phpMyAdmin tomberait en 404)" {
  env_local; sed -i 's/^TRAEFIK_PHPMYADMIN_USERS=.*/TRAEFIK_PHPMYADMIN_USERS=/' "$INFRA_ENV_FILE"
  run infra-check
  [ "$status" -eq 1 ]
  [[ "$output" == *"TRAEFIK_PHPMYADMIN_USERS vide"* ]]
}

@test "hash bcrypt avec \$ non doublé : échec" {
  env_local; sed -i 's/^TRAEFIK_PHPMYADMIN_USERS=.*/TRAEFIK_PHPMYADMIN_USERS=admin:$2y$05$abcdef/' "$INFRA_ENV_FILE"
  run infra-check
  [ "$status" -eq 1 ]
  [[ "$output" == *"non doublé"* ]]
}

@test "hash {SHA} sans \$ : accepté" {
  env_local; sed -i 's/^TRAEFIK_PHPMYADMIN_USERS=.*/TRAEFIK_PHPMYADMIN_USERS=admin:{SHA}0DPiKuNIrrVmD8IUCuw1hQxNqZc=/' "$INFRA_ENV_FILE"
  run infra-check
  [ "$status" -eq 0 ]
}


@test "prod : LETSENCRYPT_EMAIL d'exemple ou dashboard insecure : échec, les deux listés" {
  env_prod; sed -i 's/^LETSENCRYPT_EMAIL=.*/LETSENCRYPT_EMAIL=you@example.com/; s/^TRAEFIK_DASHBOARD_INSECURE=.*/TRAEFIK_DASHBOARD_INSECURE=true/' "$INFRA_ENV_FILE"
  run infra-check
  [ "$status" -eq 1 ]
  [[ "$output" == *"LETSENCRYPT_EMAIL est la valeur d'exemple"* ]]
  [[ "$output" == *"INSECURE doit être false"* ]]
  [[ "$output" == *"2 échec"* ]]
}

@test "prod : variables d'auth obligatoires ; en local elles peuvent rester vides" {
  env_prod; sed -i 's/^TRAEFIK_MAILPIT_USERS=.*/TRAEFIK_MAILPIT_USERS=/' "$INFRA_ENV_FILE"
  run infra-check
  [ "$status" -eq 1 ]
  [[ "$output" == *"TRAEFIK_MAILPIT_USERS vide"* ]]
  env_local
  run infra-check
  [ "$status" -eq 0 ]
}

@test "dossier dynamic/<ENV> absent : échec nommant le dossier" {
  env_prod; rm -r "$INFRA_ROOT/configuration/traefik2/config/dynamic/prod"
  run infra-check
  [ "$status" -eq 1 ]
  [[ "$output" == *"dynamic/prod/ absent"* ]]
}

@test "dossier dynamic/<ENV> vide : échec" {
  env_local; rm "$INFRA_ROOT/configuration/traefik2/config/dynamic/local/main.yaml"
  run infra-check
  [ "$status" -eq 1 ]
  [[ "$output" == *"dynamic/local/ est vide"* ]]
}

@test "traefik.<ENV>.yaml absent : échec" {
  env_local; rm "$INFRA_ROOT/configuration/traefik2/config/traefik.local.yaml"
  run infra-check
  [ "$status" -eq 1 ]
  [[ "$output" == *"traefik.local.yaml absent"* ]]
}

@test "local sans certificat mkcert : échec renvoyant vers make certs" {
  env_local; rm "$INFRA_ROOT/configuration/traefik2/certs/docker.localhost.pem"
  run infra-check
  [ "$status" -eq 1 ]
  [[ "$output" == *"make certs"* ]]
}

@test "prod avec TRAEFIK_BIND restreint : simple information, pas d'échec" {
  env_prod; sed -i 's/^TRAEFIK_BIND=.*/TRAEFIK_BIND=127.0.0.1:/' "$INFRA_ENV_FILE"
  run infra-check
  [ "$status" -eq 0 ]
  [[ "$output" == *"écoute restreinte"* ]]
}

@test "les échecs sont tous listés, pas seulement le premier" {
  env_local; sed -i 's/^MYSQL_ROOT_PASSWORD=.*/MYSQL_ROOT_PASSWORD=/; s/^PMA_DOMAIN=.*/PMA_DOMAIN=/' "$INFRA_ENV_FILE"
  run infra-check
  [ "$status" -eq 1 ]
  [[ "$output" == *"MYSQL_ROOT_PASSWORD vide"* ]]
  [[ "$output" == *"PMA_DOMAIN vide"* ]]
}

@test "mot de passe root d'exemple : échec en prod" {
  env_prod; sed -i 's/^MYSQL_ROOT_PASSWORD=.*/MYSQL_ROOT_PASSWORD=changeme/' "$INFRA_ENV_FILE"
  run infra-check
  [ "$status" -eq 1 ]
  [[ "$output" == *"valeur d'exemple"* ]]
}

@test "mot de passe root d'exemple : toléré et signalé en local" {
  env_local; sed -i 's/^MYSQL_ROOT_PASSWORD=.*/MYSQL_ROOT_PASSWORD=root/' "$INFRA_ENV_FILE"
  run infra-check
  [ "$status" -eq 0 ]
  [[ "$output" == *"toléré en local"* ]]
}

@test "gatus : profil inactif, variables gatus non exigées" {
  env_local
  run infra-check
  [ "$status" -eq 0 ]
  [[ "$output" == *"profil gatus inactif"* ]]
}

@test "gatus : profil actif via COMPOSE_PROFILES du .env, complet : OK" {
  env_local; gatus_on
  run infra-check
  [ "$status" -eq 0 ]
  [[ "$output" == *"présent, hors du dépôt"* ]]
  [[ "$output" == *"variables référencées toutes transmises"* ]]
}

@test "gatus : profil actif via PROFILES (make up PROFILES=gatus)" {
  env_local
  PROFILES=gatus run infra-check
  [ "$status" -eq 1 ]
  [[ "$output" == *"GATUS_CONFIG_DIR vide"* ]]
}

@test "gatus : profil actif via COMPOSE_PROFILES de l'environnement" {
  env_local
  COMPOSE_PROFILES=gatus run infra-check
  [ "$status" -eq 1 ]
  [[ "$output" == *"GATUS_CONFIG_DIR vide"* ]]
}

@test "gatus : TRAEFIK_GATUS_USERS vide : échec (page d'état en 404)" {
  env_local; gatus_on; set_var TRAEFIK_GATUS_USERS ""
  run infra-check
  [ "$status" -eq 1 ]
  [[ "$output" == *"TRAEFIK_GATUS_USERS vide"* ]]
}

@test "gatus : jeton Telegram vide : échec (Gatus n'alerterait jamais, sans erreur)" {
  env_local; gatus_on; set_var GATUS_TELEGRAM_TOKEN ""; set_var GATUS_TELEGRAM_CHAT_ID ""
  run infra-check
  [ "$status" -eq 1 ]
  [[ "$output" == *"GATUS_TELEGRAM_TOKEN vide"* ]]
  [[ "$output" == *"GATUS_TELEGRAM_CHAT_ID vide"* ]]
}

@test "gatus : hash avec \$ non doublé : échec" {
  env_local; gatus_on; set_var TRAEFIK_GATUS_USERS 'admin:$2y$05$abcdef'
  run infra-check
  [ "$status" -eq 1 ]
  [[ "$output" == *"TRAEFIK_GATUS_USERS contient un"* ]]
}

@test "gatus : GATUS_CONFIG_DIR relatif : échec" {
  env_local; gatus_on; set_var GATUS_CONFIG_DIR "configuration/gatus/example"
  run infra-check
  [ "$status" -eq 1 ]
  [[ "$output" == *"chemin absolu attendu"* ]]
}

@test "gatus : GATUS_CONFIG_DIR absent : échec nommant le dossier" {
  env_local; gatus_on; set_var GATUS_CONFIG_DIR "$SANDBOX/nulle-part"
  run infra-check
  [ "$status" -eq 1 ]
  [[ "$output" == *"dossier $SANDBOX/nulle-part absent"* ]]
}

@test "gatus : GATUS_CONFIG_DIR dans le checkout (exemple versionné) : échec" {
  env_local; gatus_on
  mkdir -p "$INFRA_ROOT/configuration/gatus/example"
  cp "$GATUS_DIR/config.yaml" "$INFRA_ROOT/configuration/gatus/example/"
  set_var GATUS_CONFIG_DIR "$INFRA_ROOT/configuration/gatus/example"
  run infra-check
  [ "$status" -eq 1 ]
  [[ "$output" == *"est dans le checkout"* ]]
}

@test "gatus : GATUS_CONFIG_DIR = lien symbolique vers le checkout : échec" {
  env_local; gatus_on
  ln -s "$INFRA_ROOT" "$SANDBOX/lien"
  set_var GATUS_CONFIG_DIR "$SANDBOX/lien"
  run infra-check
  [ "$status" -eq 1 ]
  [[ "$output" == *"est dans le checkout"* ]]
}

@test "gatus : dossier sans .yaml : échec" {
  env_local; gatus_on; mkdir -p "$SANDBOX/vide"; set_var GATUS_CONFIG_DIR "$SANDBOX/vide"
  run infra-check
  [ "$status" -eq 1 ]
  [[ "$output" == *"ne contient aucun .yaml"* ]]
}

@test "gatus : config référençant une variable non transmise au conteneur : échec" {
  env_local; gatus_on
  printf 'endpoints:\n  - name: x\n    url: "https://${SITE_DOMAIN}"\n    headers:\n      Authorization: "$API_TOKEN"\n    body: "$$literal"\n' \
    > "$GATUS_DIR/extra.yaml"
  run infra-check
  [ "$status" -eq 1 ]
  [[ "$output" == *"non transmise(s) au conteneur : API_TOKEN SITE_DOMAIN"* ]]
  [[ "$output" != *"literal"* ]]
}

@test "gatus : GATUS_DOMAIN identique à MONITORING_DOMAIN : échec" {
  env_local; gatus_on; set_var GATUS_DOMAIN monitoring.docker.test
  run infra-check
  [ "$status" -eq 1 ]
  [[ "$output" == *"GATUS_DOMAIN = MONITORING_DOMAIN"* ]]
}

@test "gatus : l'exemple versionné passe les contrôles fichier en prod" {
  env_prod; gatus_on
  run infra-check
  [ "$status" -eq 0 ]
}

# --- glitchtip ------------------------------------------------------------------
glitchtip_on() {
  cat >> "$INFRA_ENV_FILE" <<'EOF'
COMPOSE_PROFILES=glitchtip
GLITCHTIP_DOMAIN=errors.docker.test
GLITCHTIP_SECRET_KEY=0123456789abcdef0123456789abcdef
GLITCHTIP_DB_PASSWORD=fedcba9876543210
EOF
}

@test "glitchtip : profil inactif, variables non exigées" {
  env_local
  run infra-check
  [ "$status" -eq 0 ]
  [[ "$output" == *"profil glitchtip inactif"* ]]
}

@test "glitchtip : profil actif, complet : OK en local et en prod" {
  env_local; glitchtip_on
  run infra-check
  [ "$status" -eq 0 ]
  [[ "$output" == *"GLITCHTIP_SECRET_KEY renseignée (glitchtip)"* ]]
  env_prod; glitchtip_on
  run infra-check
  [ "$status" -eq 0 ]
}

@test "glitchtip : profil actif via PROFILES, variables absentes : échec" {
  env_local
  PROFILES=glitchtip run infra-check
  [ "$status" -eq 1 ]
  [[ "$output" == *"GLITCHTIP_DOMAIN vide"* ]]
  [[ "$output" == *"GLITCHTIP_SECRET_KEY vide"* ]]
  [[ "$output" == *"GLITCHTIP_DB_PASSWORD vide"* ]]
}

@test "glitchtip : clé secrète courte : échec" {
  env_local; glitchtip_on; set_var GLITCHTIP_SECRET_KEY change_me
  run infra-check
  [ "$status" -eq 1 ]
  [[ "$output" == *"GLITCHTIP_SECRET_KEY trop courte"* ]]
}

@test "glitchtip : mot de passe de base avec @ (casse DATABASE_URL) : échec" {
  env_local; glitchtip_on; set_var GLITCHTIP_DB_PASSWORD 'ab@cd'
  run infra-check
  [ "$status" -eq 1 ]
  [[ "$output" == *"GLITCHTIP_DB_PASSWORD contient un caractère interdit"* ]]
}

@test "glitchtip : domaine avec schéma : échec" {
  env_local; glitchtip_on; set_var GLITCHTIP_DOMAIN 'https://errors.docker.test'
  run infra-check
  [ "$status" -eq 1 ]
  [[ "$output" == *"nom d'hôte seul attendu"* ]]
}

@test "glitchtip : domaine identique à MAILPIT_DOMAIN : échec" {
  env_local; glitchtip_on; set_var GLITCHTIP_DOMAIN mailer.docker.test
  run infra-check
  [ "$status" -eq 1 ]
  [[ "$output" == *"GLITCHTIP_DOMAIN = MAILPIT_DOMAIN"* ]]
}

# --- série MySQL : faux `docker` qui répond pour les réseaux, compose config et le conteneur MySQL.
# STUB_MYSQL_IMAGE = image du conteneur en service (vide : aucun conteneur).
mysql_stub() {
  export INFRA_SKIP_DOCKER=0
  mkdir -p "$SANDBOX/bin"
  cat > "$SANDBOX/bin/docker" <<'STUB'
#!/usr/bin/env bash
case "$1" in
  inspect) [ -n "${STUB_MYSQL_IMAGE:-}" ] && { echo "$STUB_MYSQL_IMAGE"; exit 0; }; exit 1 ;;
  *) exit 0 ;;
esac
STUB
  chmod +x "$SANDBOX/bin/docker"
  PATH="$SANDBOX/bin:$PATH"
  printf 'services:\n  mysql:\n    image: %s\n    container_name: infra_mysql_8_0\n' "$1" > "$INFRA_ROOT/compose.yml"
}

@test "mysql : même série en service et dans compose.yml : OK" {
  env_prod; mysql_stub mysql:8.4; export STUB_MYSQL_IMAGE=mysql:8.4.13
  run infra-check
  [ "$status" -eq 0 ]
  [[ "$output" == *"série 8.4 en service = compose.yml"* ]]
}

@test "mysql : montée de série non confirmée : échec, renvoi au runbook" {
  env_prod; mysql_stub mysql:8.4; export STUB_MYSQL_IMAGE=mysql:8.0
  run infra-check
  [ "$status" -eq 1 ]
  [[ "$output" == *"MySQL 8.0 en service, 8.4 dans compose.yml"* ]]
  [[ "$output" == *"MYSQL_UPGRADE_CONFIRMED=1"* ]]
}

@test "mysql : montée de série confirmée : OK" {
  env_prod; mysql_stub mysql:8.4; export STUB_MYSQL_IMAGE=mysql:8.0 MYSQL_UPGRADE_CONFIRMED=1
  run infra-check
  [ "$status" -eq 0 ]
  [[ "$output" == *"8.0 → 8.4 confirmé"* ]]
}

@test "mysql : descente de série : échec même confirmée" {
  env_prod; mysql_stub mysql:8.0; export STUB_MYSQL_IMAGE=mysql:8.4 MYSQL_UPGRADE_CONFIRMED=1
  run infra-check
  [ "$status" -eq 1 ]
  [[ "$output" == *"une série antérieure ne démarre pas"* ]]
}

@test "mysql : aucun conteneur en service (premier démarrage) : OK" {
  env_prod; mysql_stub mysql:8.4; export STUB_MYSQL_IMAGE=
  run infra-check
  [ "$status" -eq 0 ]
  [[ "$output" == *"aucun conteneur infra_mysql_8_0"* ]]
}

@test "mysql : compose.yml versionné déclare la série 8.4" {
  run grep -E '^[[:space:]]*image:[[:space:]]*mysql:8\.4([[:space:]]|$)' "$ROOT/compose.yml"
  [ "$status" -eq 0 ]
}

@test "mariadb : compose.yml versionné déclare la série 11.8, un healthcheck et la configuration montée" {
  run grep -E '^[[:space:]]*image:[[:space:]]*mariadb:11\.8\.[0-9]+([[:space:]]|$)' "$ROOT/compose.yml"
  [ "$status" -eq 0 ]
  run grep -E 'healthcheck\.sh --connect --innodb_initialized' "$ROOT/compose.yml"
  [ "$status" -eq 0 ]
  run grep -F './configuration/mariadb_11_8/conf.d:/etc/mysql/conf.d:ro' "$ROOT/compose.yml"
  [ "$status" -eq 0 ]
  run grep -F 'MariaDB 11.8' "$ROOT/compose.yml"
  [ "$status" -eq 0 ]
}

@test "mariadb : configuration serveur alignée sur MySQL 8.4 (utf8mb4, unicode_ci, sql_mode strict)" {
  conf="$ROOT/configuration/mariadb_11_8/conf.d/10-infra.cnf"
  run grep -E '^character-set-server[[:space:]]*=[[:space:]]*utf8mb4$' "$conf"; [ "$status" -eq 0 ]
  run grep -E '^collation-server[[:space:]]*=[[:space:]]*utf8mb4_unicode_ci$' "$conf"; [ "$status" -eq 0 ]
  run grep -E '^sql_mode[[:space:]]*=[[:space:]]*ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION$' "$conf"; [ "$status" -eq 0 ]
  run grep -E '^max_allowed_packet[[:space:]]*=[[:space:]]*64M$' "$conf"; [ "$status" -eq 0 ]
}

@test "glitchtip : Brevo complet (backend, clé, expéditeur) : OK" {
  env_prod; glitchtip_on
  printf 'GLITCHTIP_EMAIL_BACKEND=anymail.backends.sendinblue.EmailBackend\nGLITCHTIP_BREVO_API_KEY=xkeysib-abc\nGLITCHTIP_FROM_EMAIL=no-reply@example.org\n' >> "$INFRA_ENV_FILE"
  run infra-check
  [ "$status" -eq 0 ]
  [[ "$output" == *"envoi des e-mails configuré"* ]]
}

@test "glitchtip : clé Brevo sans backend : échec (aucun mail ne partirait)" {
  env_local; glitchtip_on
  printf 'GLITCHTIP_BREVO_API_KEY=xkeysib-abc\nGLITCHTIP_FROM_EMAIL=no-reply@example.org\n' >> "$INFRA_ENV_FILE"
  run infra-check
  [ "$status" -eq 1 ]
  [[ "$output" == *"aucun mail ne partirait"* ]]
}

@test "glitchtip : backend Brevo sans clé, ou sans expéditeur : échec" {
  env_local; glitchtip_on
  printf 'GLITCHTIP_EMAIL_BACKEND=anymail.backends.sendinblue.EmailBackend\n' >> "$INFRA_ENV_FILE"
  run infra-check
  [ "$status" -eq 1 ]
  [[ "$output" == *"sans GLITCHTIP_BREVO_API_KEY"* ]]
  printf 'GLITCHTIP_BREVO_API_KEY=xkeysib-abc\n' >> "$INFRA_ENV_FILE"
  run infra-check
  [ "$status" -eq 1 ]
  [[ "$output" == *"GLITCHTIP_FROM_EMAIL vide"* ]]
}

@test "glitchtip : backend brevo (nouveau nom) refusé, EMAIL_URL + backend refusés" {
  env_local; glitchtip_on
  printf 'GLITCHTIP_EMAIL_BACKEND=anymail.backends.brevo.EmailBackend\nGLITCHTIP_EMAIL_URL=smtp+tls://u:p@h:587\nGLITCHTIP_FROM_EMAIL=a@b.c\n' >> "$INFRA_ENV_FILE"
  run infra-check
  [ "$status" -eq 1 ]
  [[ "$output" == *"prendre anymail.backends.sendinblue.EmailBackend"* ]]
  [[ "$output" == *"n'en garder qu'un"* ]]
}

@test "glitchtip : sans configuration d'envoi, signalé sans échec" {
  env_local; glitchtip_on
  run infra-check
  [ "$status" -eq 0 ]
  [[ "$output" == *"jamais envoyés"* ]]
}

# --- Override local sans basic-auth (compose.local-noauth.yml) -----------------
noauth_on() { echo "COMPOSE_FILE=compose.yml:compose.local-noauth.yml" >> "$INFRA_ENV_FILE"; }

@test "noauth : local, TRAEFIK_PHPMYADMIN_USERS vide : OK, signalé" {
  env_local; noauth_on; set_var TRAEFIK_PHPMYADMIN_USERS ""
  run infra-check
  [ "$status" -eq 0 ]
  [[ "$output" == *"sans basic-auth"* ]]
  [[ "$output" == *"127.0.0.1:"* ]]
}

@test "noauth : local, gatus actif, TRAEFIK_GATUS_USERS vide : OK" {
  env_local; gatus_on; noauth_on; set_var TRAEFIK_GATUS_USERS ""
  run infra-check
  [ "$status" -eq 0 ]
}

@test "noauth : ENV=prod : échec, même avec les hash renseignés" {
  env_prod; noauth_on
  run infra-check
  [ "$status" -eq 1 ]
  [[ "$output" == *"compose.local-noauth.yml"*"ENV=local"* ]]
}

@test "noauth : COMPOSE_FILE de l'environnement compte aussi : ENV=prod : échec" {
  env_prod
  COMPOSE_FILE=compose.yml:compose.local-noauth.yml run infra-check
  [ "$status" -eq 1 ]
  [[ "$output" == *"compose.local-noauth.yml"* ]]
}

@test "noauth : ENV=prod, TRAEFIK_PHPMYADMIN_USERS reste obligatoire" {
  env_prod; noauth_on; set_var TRAEFIK_PHPMYADMIN_USERS ""
  run infra-check
  [ "$status" -eq 1 ]
  [[ "$output" == *"TRAEFIK_PHPMYADMIN_USERS vide"* ]]
}

@test "noauth : local, écoute sur toutes les interfaces : échec" {
  for bind in "" "0.0.0.0:"; do
    env_local; noauth_on; set_var TRAEFIK_BIND "$bind"
    run infra-check
    [ "$status" -eq 1 ]
    [[ "$output" == *"toutes les interfaces"* ]]
  done
}

@test "sans noauth : TRAEFIK_BIND vide en local reste accepté (comportement inchangé)" {
  env_local; set_var TRAEFIK_BIND ""
  run infra-check
  [ "$status" -eq 0 ]
}

@test "compose.yml : phpMyAdmin et Gatus gardent leur basic-auth en dur (échec fermé)" {
  grep -q '"traefik.http.routers.phpmyadmin.middlewares=phpmyadmin-auth"' "$ROOT/compose.yml"
  grep -q '"traefik.http.routers.gatus.middlewares=gatus-auth"' "$ROOT/compose.yml"
}

@test "compose.local-noauth.yml ne retire que les middlewares de phpMyAdmin et Gatus" {
  f="$ROOT/compose.local-noauth.yml"
  [ -f "$f" ]
  labels="$(grep -E '^\s*- "' "$f" | sed -E 's/^\s*- "(.*)"\s*$/\1/' | sort)"
  [ "$labels" = "$(printf '%s\n' 'traefik.http.routers.gatus.middlewares=' 'traefik.http.routers.phpmyadmin.middlewares=')" ]
}
