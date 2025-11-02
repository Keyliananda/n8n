# ⚡ Quick Start Guide

Die schnellste Methode, um n8n auf Hetzner zu deployen.

## 🚀 In 4 Schritten zu deinem n8n Server

### 1️⃣ Hetzner Server erstellen (5 Min)

```
Hetzner Console → Add Server
- Ubuntu 24.04 LTS
- CPX21 (4GB RAM)
- SSH Key hinzufügen
- Firewall: 22, 80, 443
```

### 2️⃣ DNS konfigurieren (2 Min)

```
A-Record: n8n.deinedomain.tld → [Server-IP]
```

### 3️⃣ Server Setup (10 Min)

```bash
# Repository klonen (lokal)
git clone <dein-repo> && cd n8n

# Setup-Script zum Server kopieren
scp scripts/setup-hetzner-server.sh root@[SERVER-IP]:~/

# Auf Server verbinden und Setup ausführen
ssh root@[SERVER-IP]
chmod +x setup-hetzner-server.sh
./setup-hetzner-server.sh

# Logout und als 'deploy' wieder einloggen
exit
ssh deploy@[SERVER-IP]
```

### 4️⃣ n8n Deployment (5 Min)

```bash
# Repository auf Server klonen
cd /opt
sudo git clone <dein-repo> n8n-repo
sudo chown -R deploy:deploy n8n-repo

# Deploy starten (Stage A für Einsteiger)
cd n8n-repo
./scripts/deploy.sh stage-a

# .env konfigurieren wenn aufgefordert:
# - N8N_HOST=n8n.deinedomain.tld
# - CADDY_EMAIL=admin@deinedomain.tld
# Enter drücken zum Fortfahren
```

### ✅ Fertig!

Öffne `https://n8n.deinedomain.tld` und erstelle deinen Admin-Account!

---

## 📚 Was als Nächstes?

### Management Commands
```bash
cd /opt/n8n

# Status
docker compose ps

# Logs
docker compose logs -f

# Backup
/opt/n8n-repo/scripts/backup.sh

# Monitoring
/opt/n8n-repo/scripts/monitor.sh
```

### Für Production: Upgrade zu Stage B
```bash
# Mit Redis Queue, Worker-Scaling, S3 Storage
./scripts/deploy.sh stage-b
```

### Workflow-Templates
- https://n8n.io/workflows
- https://docs.n8n.io/try-it-out/

---

## 🆘 Probleme?

**n8n nicht erreichbar?**
```bash
cd /opt/n8n
docker compose logs caddy n8n
```

**Let's Encrypt Fehler?**
```bash
# DNS prüfen
nslookup n8n.deinedomain.tld

# Sollte deine Server-IP zeigen
```

**Mehr Hilfe:** Siehe [README.md](README.md#-troubleshooting)

---

## 💰 Kosten-Übersicht

| Item | Preis/Monat |
|------|-------------|
| CPX21 Server | ~8,50 EUR |
| + Backups | ~1,70 EUR |
| Domain | ~1 EUR |
| **Total** | **~11 EUR** |

vs. n8n Cloud: ab 20 USD/Monat (~18 EUR)

**Du sparst ~7 EUR/Monat + volle Kontrolle!** 🎉
