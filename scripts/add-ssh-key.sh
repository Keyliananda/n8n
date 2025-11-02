#!/usr/bin/env bash
# Führe dieses Script auf dem Hetzner Server aus (via Browser Console)

# Public Key
SSH_KEY="ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAACAQDalsm+hbvqyTbPtmKSsWeCFk99CyNW1dJAIJJFOMoiDKQVA7bgH3bmdOz6a04YpWOC4WCQhs2/mZ5QI3yE3Vu6DB0+3cj87XS74/koSCUnHCXNgZ3Co9RHFhfwEzOkLDbKUKMlwaQKz/4k/Li4GhRL7MrIp5fkkm3UYefa6J7AXLh+uY3toCijdSbP9HBEKVX9bP72o2vBCZxJZZDWXZd3mEJZda+fYuofIbRUM8XoNcP9QkDDSro6REXebek8B8A0PqDrIhjT3Ap7R9wyrd5ex9PFnKcaL09zvBNZETOAvt+uXIazlEDKUyPvYpYG80UFHi4GNl8DMuK/ACwX3i911sRjOmQfdhc9H0BGjEq0JQxpzucF3lpLXQYclz69RUmwsCqPaaBYJlIu+mAnNvRKi09XnfZuRVvNd2v/WbK5c85NJHDqiF815IO1w9+WSkYWXyES44CphMilf5ryI0N2DOgd1nF3En4crUJy0B6cASRhlx1A4HYhxRVdthNjy5D6Y4njbqedTqVUQg5ePL3CZCya+OGPosVKHpG2ly5B8JoPH+BnFAVmkrFBhdw6mnV7jRi5RXwy8n5MCHxrMl79IDkmqxXIB835mBSRfmzzQrgpkI97s09kd63kGU0I8yW6h9wTU0aYzUyizY882uqTqqQKo0CFeKJ0Ki5vEKRIwQ== kiliander@me.com"

echo "Füge SSH Key hinzu..."

# Erstelle .ssh Verzeichnis falls nicht vorhanden
mkdir -p ~/.ssh
chmod 700 ~/.ssh

# Füge Key zu authorized_keys hinzu
echo "$SSH_KEY" >> ~/.ssh/authorized_keys

# Setze korrekte Permissions
chmod 600 ~/.ssh/authorized_keys

# Entferne Duplikate
sort -u ~/.ssh/authorized_keys -o ~/.ssh/authorized_keys

echo "✅ SSH Key hinzugefügt!"
echo ""
echo "Teste jetzt von deinem Mac:"
echo "  ssh root@157.180.66.147"
