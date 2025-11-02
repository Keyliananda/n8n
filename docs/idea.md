Mega—hier ist eine praxistaugliche, devops‑feste Roadmap für deinen eigenen n8n‑Server auf einem Hetzner‑Server. Ich packe dir zwei Ausbaustufen rein:
	•	Stufe A (solide Basis): Single‑Node n8n hinter Reverse‑Proxy, mit PostgreSQL.
	•	Stufe B (production‑ready Scale): Queue‑Mode mit Redis + getrennten Workern + dediziertem Webhook‑Prozessor.

Dazu bekommst du direkt lauffähige docker-compose.yml‑Beispiele, eine sichere Grundkonfiguration, Backup/Monitoring und Upgrade‑Playbook.

⸻

0) Architektur auf dem Bierdeckel
	•	DNS: n8n.deinedomain.tld → öffentliche IP deines Hetzner‑Servers
	•	Reverse‑Proxy: Caddy (Auto‑TLS via Let’s Encrypt), alternativ Traefik
	•	n8n: Containerisiert, PostgreSQL als DB (SQLite nur für Spielwiese)
	•	Binary Data: lokal (Filesystem) oder S3‑kompatibel (für Queue‑Mode empfohlen/teils erforderlich)  ￼
	•	Scale (optional): Queue‑Mode mit Redis, Workern und getrenntem Webhook‑Prozessor. Webhooks per Proxy direkt an den Webhook‑Dienst routen.  ￼

⸻

1) Hetzner vorbereiten (Cloud Server)
	1.	Server wählen: Ubuntu 24.04 LTS reicht. Starte mit z. B. CPX21 (4 GB/2vCPU) und skaliere später.
	2.	Backups & Snapshots aktivieren: In der Hetzner Console Backups einschalten (7 Slots, FIFO) und ad‑hoc Snapshots für Upgrades anlegen.  ￼
	3.	Firewall (Hetzner Cloud Firewall): Inbound nur 22 (deine IP), 80, 443 erlauben. Alles andere dicht.  ￼

Tipp: Hetzner‑Object‑Storage (S3‑kompatibel) als günstiges Binary‑/Backup‑Ziel vorsehen.  ￼

⸻

2) OS‑Baseline & Docker

# SSH als root, dann:
adduser deploy && usermod -aG sudo deploy
rsync -a ~/.ssh /home/deploy/ && chown -R deploy:deploy /home/deploy/.ssh
# SSH hardening: PermitRootLogin no, PasswordAuthentication no

sudo apt update && sudo apt -y upgrade
sudo apt -y install ca-certificates curl ufw fail2ban

# Docker + Compose Plugin
curl -fsSL https://get.docker.com | sh
sudo usermod -aG docker deploy
newgrp docker

UFW:

sudo ufw default deny incoming
sudo ufw allow OpenSSH
sudo ufw allow 80,443/tcp
sudo ufw enable

(Alternativ nutzt du nur die Hetzner‑Firewall.)

⸻

3) Domain & TLS
	•	Setze einen A‑Record auf die Server‑IP.
	•	Caddy/Traefik besorgt automatisch Let’s Encrypt Zertifikate.

⸻

4) Environment‑Schlüsselvariablen verstehen (Kernpunkte)
	•	WEBHOOK_URL: explizit setzen, wenn Reverse‑Proxy/LB im Spiel ist, sonst registrieren Trigger falsche URLs.  ￼
	•	N8N_ENCRYPTION_KEY: unbedingt setzen und für alle Instanzen gleich nutzen (Main/Worker/Webhook), sonst sind Credentials nicht lesbar. openssl rand -hex 32.  ￼
	•	DB_TYPE=postgresdb + DB_POSTGRESDB_* Variablen für Postgres.  ￼
	•	Timezone: GENERIC_TIMEZONE=Europe/Berlin (steuert Cron/Schedule‑Nodes korrekt). Optional zusätzlich TZ.  ￼
	•	Binary Data (Dateien, Bilder, Attachments):
– Default: RAM → gut für kleine Flows
– Filesystem: N8N_DEFAULT_BINARY_DATA_MODE=filesystem
– S3 extern (Enterprise): N8N_AVAILABLE_BINARY_DATA_MODES=filesystem,s3 + N8N_DEFAULT_BINARY_DATA_MODE=s3 + S3‑Creds (siehe Stufe B). Queue‑Mode unterstützt Filesystem nicht → nutze S3.  ￼
	•	Diagnostik abschalten (optional): N8N_DIAGNOSTICS_ENABLED=false etc.  ￼
	•	Community Nodes erlauben: N8N_COMMUNITY_PACKAGES_ENABLED=true (Default ist true).  ￼

⸻

5) Stufe A – Solide Single‑Node (Caddy + n8n + Postgres)

Struktur

project/
  docker-compose.yml
  .env
  caddy/Caddyfile
  local_files/           # optional: Dateien, die Workflows erzeugen/lesen

.env (Beispiel anpassen)

# Domain
N8N_HOST=n8n.deinedomain.tld

# Postgres
POSTGRES_USER=n8n
POSTGRES_PASSWORD=changeMeStrong
POSTGRES_DB=n8n

# n8n
N8N_ENCRYPTION_KEY=__OUTPUT_VON_OPENSSL__
GENERIC_TIMEZONE=Europe/Berlin

docker-compose.yml

services:
  postgres:
    image: postgres:16-alpine
    environment:
      POSTGRES_USER: ${POSTGRES_USER}
      POSTGRES_PASSWORD: ${POSTGRES_PASSWORD}
      POSTGRES_DB: ${POSTGRES_DB}
    volumes:
      - postgres_data:/var/lib/postgresql/data
    healthcheck:
      test: ["CMD", "pg_isready", "-U", "${POSTGRES_USER}"]
      interval: 10s
      timeout: 5s
      retries: 5

  n8n:
    image: docker.n8n.io/n8nio/n8n:1.117.3
    # pinnen statt "latest", Upgrades kontrolliert ausrollen
    environment:
      DB_TYPE: postgresdb
      DB_POSTGRESDB_HOST: postgres
      DB_POSTGRESDB_PORT: "5432"
      DB_POSTGRESDB_DATABASE: ${POSTGRES_DB}
      DB_POSTGRESDB_USER: ${POSTGRES_USER}
      DB_POSTGRESDB_PASSWORD: ${POSTGRES_PASSWORD}

      N8N_HOST: ${N8N_HOST}
      N8N_PORT: "5678"
      N8N_PROTOCOL: https
      WEBHOOK_URL: https://${N8N_HOST}/
      N8N_ENCRYPTION_KEY: ${N8N_ENCRYPTION_KEY}
      GENERIC_TIMEZONE: ${GENERIC_TIMEZONE}

      # optional härten
      N8N_DIAGNOSTICS_ENABLED: "false"
      N8N_VERSION_NOTIFICATIONS_ENABLED: "false"
    volumes:
      - n8n_data:/home/node/.n8n
      - ./local_files:/files
    depends_on:
      - postgres

  caddy:
    image: caddy:2
    ports:
      - "80:80"
      - "443:443"
    volumes:
      - ./caddy/Caddyfile:/etc/caddy/Caddyfile:ro
      - caddy_data:/data
      - caddy_config:/config
    depends_on:
      - n8n

volumes:
  postgres_data:
  n8n_data:
  caddy_data:
  caddy_config:

caddy/Caddyfile

{
  email you@example.com
}

n8n.deinedomain.tld {
  encode gzip zstd
  reverse_proxy n8n:5678 {
    flush_interval -1
  }
}

Warum so?
– Postgres statt SQLite ist der empfohlene Weg für produktive Nutzung.  ￼
– WEBHOOK_URL korrekt gesetzt, sonst registrieren Trigger/Nodes falsche Callbacks.  ￼
– Caddy holt TLS‑Zertifikate automatisch. Die Hetzner‑Anleitung nutzt genau dieses Setup als Referenz.  ￼

Starten/Updaten

docker compose pull
docker compose up -d
# spätere Updates:
docker compose pull && docker compose up -d

(Genau so skizziert in den offiziellen n8n‑Server‑Setups.)  ￼

⸻

6) Stufe B – Queue‑Mode & Scale (Redis + Worker + Webhook)

Wird’s ernst (Webhooks/Last/Parallelität), nimm Queue‑Mode:
	•	Redis als Broker
	•	Main für UI/Timer
	•	Worker führen Flows aus (n8n worker --concurrency=…)
	•	Webhook‑Prozessor entgegnet Webhooks (Proxy routet /webhook* hierhin)
	•	Binary Data: In Queue‑Mode kein Filesystem → S3‑Storage aktivieren (Enterprise‑Feature).  ￼

Zusätzliche .env Keys für S3 (Hetzner Object Storage geht auch)

# S3 Endpunkt/Region/Bucket/Creds
N8N_AVAILABLE_BINARY_DATA_MODES=filesystem,s3
N8N_DEFAULT_BINARY_DATA_MODE=s3
N8N_EXTERNAL_STORAGE_S3_HOST=eu-central-1.s3.eu-central-1.amazonaws.com   # Beispiel; bei Hetzner deren Host nutzen
N8N_EXTERNAL_STORAGE_S3_BUCKET_NAME=n8n-bucket
N8N_EXTERNAL_STORAGE_S3_BUCKET_REGION=eu-central-1
N8N_EXTERNAL_STORAGE_S3_ACCESS_KEY=...
N8N_EXTERNAL_STORAGE_S3_ACCESS_SECRET=...

(Variable‑Namen & Aktivierung sind so in den offiziellen Docs beschrieben.)  ￼

docker-compose.yml (Kurzfassung)

services:
  redis:
    image: redis:7-alpine
    command: ["redis-server","--save","", "--appendonly","no"]

  postgres:
    image: postgres:16-alpine
    environment:
      POSTGRES_USER: ${POSTGRES_USER}
      POSTGRES_PASSWORD: ${POSTGRES_PASSWORD}
      POSTGRES_DB: ${POSTGRES_DB}
    volumes: [ "postgres_data:/var/lib/postgresql/data" ]

  n8n-main:
    image: docker.n8n.io/n8nio/n8n:1.117.3
    environment:
      EXECUTIONS_MODE: queue
      QUEUE_BULL_REDIS_HOST: redis
      N8N_DISABLE_PRODUCTION_MAIN_PROCESS: "true"  # Webhooks nur im Webhook-Prozessor
      DB_TYPE: postgresdb
      DB_POSTGRESDB_HOST: postgres
      DB_POSTGRESDB_PORT: "5432"
      DB_POSTGRESDB_DATABASE: ${POSTGRES_DB}
      DB_POSTGRESDB_USER: ${POSTGRES_USER}
      DB_POSTGRESDB_PASSWORD: ${POSTGRES_PASSWORD}
      N8N_HOST: ${N8N_HOST}
      N8N_PORT: "5678"
      N8N_PROTOCOL: https
      WEBHOOK_URL: https://${N8N_HOST}/
      N8N_ENCRYPTION_KEY: ${N8N_ENCRYPTION_KEY}
      GENERIC_TIMEZONE: ${GENERIC_TIMEZONE}
      # S3 (Enterprise) – s.o.
      N8N_AVAILABLE_BINARY_DATA_MODES: ${N8N_AVAILABLE_BINARY_DATA_MODES}
      N8N_DEFAULT_BINARY_DATA_MODE: ${N8N_DEFAULT_BINARY_DATA_MODE}
      N8N_EXTERNAL_STORAGE_S3_HOST: ${N8N_EXTERNAL_STORAGE_S3_HOST}
      N8N_EXTERNAL_STORAGE_S3_BUCKET_NAME: ${N8N_EXTERNAL_STORAGE_S3_BUCKET_NAME}
      N8N_EXTERNAL_STORAGE_S3_BUCKET_REGION: ${N8N_EXTERNAL_STORAGE_S3_BUCKET_REGION}
      N8N_EXTERNAL_STORAGE_S3_ACCESS_KEY: ${N8N_EXTERNAL_STORAGE_S3_ACCESS_KEY}
      N8N_EXTERNAL_STORAGE_S3_ACCESS_SECRET: ${N8N_EXTERNAL_STORAGE_S3_ACCESS_SECRET}
    volumes: [ "n8n_data:/home/node/.n8n" ]
    depends_on: [ postgres, redis ]

  n8n-worker:
    image: docker.n8n.io/n8nio/n8n:1.117.3
    command: ["n8n","worker","--concurrency=5"]
    environment:
      EXECUTIONS_MODE: queue
      QUEUE_BULL_REDIS_HOST: redis
      DB_TYPE: postgresdb
      DB_POSTGRESDB_HOST: postgres
      DB_POSTGRESDB_PORT: "5432"
      DB_POSTGRESDB_DATABASE: ${POSTGRES_DB}
      DB_POSTGRESDB_USER: ${POSTGRES_USER}
      DB_POSTGRESDB_PASSWORD: ${POSTGRES_PASSWORD}
      N8N_ENCRYPTION_KEY: ${N8N_ENCRYPTION_KEY}
    depends_on: [ postgres, redis ]
    scale: 2   # docker compose up -d --scale n8n-worker=3

  n8n-webhook:
    image: docker.n8n.io/n8nio/n8n:1.117.3
    command: ["n8n","webhook"]
    environment:
      EXECUTIONS_MODE: queue
      QUEUE_BULL_REDIS_HOST: redis
      DB_TYPE: postgresdb
      DB_POSTGRESDB_HOST: postgres
      DB_POSTGRESDB_PORT: "5432"
      DB_POSTGRESDB_DATABASE: ${POSTGRES_DB}
      DB_POSTGRESDB_USER: ${POSTGRES_USER}
      DB_POSTGRESDB_PASSWORD: ${POSTGRES_PASSWORD}
      N8N_HOST: ${N8N_HOST}
      N8N_PORT: "5678"
      N8N_PROTOCOL: https
      WEBHOOK_URL: https://${N8N_HOST}/
      N8N_ENCRYPTION_KEY: ${N8N_ENCRYPTION_KEY}
    depends_on: [ postgres, redis ]

  caddy:
    image: caddy:2
    ports: [ "80:80", "443:443" ]
    volumes:
      - ./caddy/Caddyfile:/etc/caddy/Caddyfile:ro
      - caddy_data:/data
      - caddy_config:/config
    depends_on: [ n8n-main, n8n-webhook ]

volumes:
  postgres_data:
  n8n_data:
  caddy_data:
  caddy_config:

caddy/Caddyfile für Path‑Routing

{
  email you@example.com
}

n8n.deinedomain.tld {
  encode gzip zstd

  @webhooks path /webhook/* /webhook-test/* /form/*
  handle @webhooks {
    reverse_proxy n8n-webhook:5678
  }

  handle {
    reverse_proxy n8n-main:5678 {
      flush_interval -1
    }
  }
}

Warum genau so? Offiziell wird für Queue‑Mode gefordert/empfohlen:
	•	EXECUTIONS_MODE=queue, Redis‑VARS setzen, Worker/Webhook separat starten,
	•	Webhooks per Load‑Balancer/Proxy gezielt auf Webhook‑Prozessor routen.  ￼

⸻

7) Sicherheit & Hardening (Kernpunkte)
	•	Zugriff nur über 443/HTTPs; Port 5678 nicht publishen (nur intern im Compose‑Netz).
	•	Hetzner Cloud Firewall strikt lassen + optional ufw (Defense in Depth).  ￼
	•	Cookies sicher: Standard ist Secure‑Cookie (passend zu HTTPS). Lass das aktiv.  ￼
	•	Telemetry/Version‑Checks optional deaktivieren.  ￼
	•	OIDC/SAML SSO (Enterprise): Über UI konfigurierbar; OIDC‑Doku hier.  ￼

⸻

8) Backups (DB + Konfig + optional Binary Data)

Varianten
	•	Hetzner Backups/Snapshots (einfach, grobgranular).  ￼
	•	Postgres Dump (feingranular, automatisierbar):

mkdir -p /opt/backups && cat >/opt/backups/pg-backup.sh <<'SH'
#!/usr/bin/env bash
TS=$(date +%F_%H%M)
docker exec -t $(docker ps -qf "name=postgres") \
  pg_dump -U "$POSTGRES_USER" "$POSTGRES_DB" \
  | gzip > /opt/backups/n8n_${TS}.sql.gz
# nach Hetzner Object Storage (S3) hochladen? -> awscli/MinIO mc verwenden
SH
chmod +x /opt/backups/pg-backup.sh


	•	Binary Data im Queue‑Mode in S3 ablegen (Lifecycle Policies zum automatischen Löschen setzen).  ￼

Dokumentation Hetzner Object Storage (S3) findest du hier.  ￼

⸻

9) Monitoring & Logs
	•	Prometheus‑Metriken aktivieren: N8N_METRICS=true (liefert /metrics).  ￼
	•	Logs steuern: N8N_LOG_LEVEL=info|debug, N8N_LOG_OUTPUT=console,file.  ￼
	•	Optional: Grafana/Prometheus stack daneben (n8n, Proxy, System).

⸻

10) Upgrade‑Strategie
	1.	Snapshot/Backup erstellen.  ￼
	2.	Images ziehen & Containern neu starten:

docker compose pull && docker compose up -d

(Offizielle Methode laut n8n‑Docker‑Compose‑Doku.)  ￼

	3.	Smoke‑Tests: UI lädt, Webhooks feuern, Worker ziehen Jobs.

⸻

11) Community‑Nodes
	•	Aktivierung via N8N_COMMUNITY_PACKAGES_ENABLED (Default true). Installation direkt in der n8n‑UI; Troubleshooting/Flags in den Docs.  ￼

⸻

12) Typische Stolpersteine & Gegenmaßnahmen
	•	Webhook registriert falsche URL: WEBHOOK_URL passend setzen (auch hinter Proxy/LB).  ￼
	•	Credentials plötzlich „weg“: gleicher N8N_ENCRYPTION_KEY für Main/Worker/Webhook.  ￼
	•	Queue‑Mode + Filesystem: nicht unterstützt → S3 einschalten (Enterprise).  ￼
	•	Zeitzonen‑Chaos: GENERIC_TIMEZONE setzen; Cron‑Nodes prüfen.  ￼

⸻

13) Wann welche Stufe?
	•	Stufe A: < ~100 Workflows, moderate Webhooks, einfache Teamnutzung.
	•	Stufe B: Viele parallele Runs, Latenz‑kritische Webhooks, große Dateien → Worker + S3 + Metriken.

⸻

14) Bonus – Alternativen & Erweiterungen
	•	Reverse‑Proxy: Traefik statt Caddy (Labels, Auto‑TLS) – Geschmackssache.
	•	Zero‑Trust‑Zugang: Vorangeschaltete Access‑Lösungen (z. B. Cloudflare Access) oder n8n‑SSO (Enterprise).  ￼

⸻

TL;DR – Quickstart (Stufe A)
	1.	Hetzner Server erstellen, Backups aktivieren, Firewall (22/80/443).  ￼
	2.	Docker installieren, DNS → Server-IP zeigen lassen.
	3.	Repo‑Ordner wie oben erstellen, .env füllen (N8N_ENCRYPTION_KEY, WEBHOOK_URL, Postgres‑Creds).  ￼
	4.	docker compose up -d → https://n8n.deinedomain.tld.

Wenn du magst, sag mir kurz, ob du direkt Queue‑Mode willst oder erstmal mit Stufe A startest—ich passe dir das Compose/Proxy‑Routing dann genau auf deinen Domainnamen und deine Präferenzen an (auch mit Traefik statt Caddy).