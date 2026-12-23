#!/bin/bash
# À lancer une seule fois, en root, depuis ce dossier.
set -eu; cd "$(dirname "$0")"
for c in git curl docker python3 flock systemctl; do command -v $c >/dev/null || { echo "Il manque : $c"; exit 1; }; done
install -m 755 hainoflow-auto-deploy.sh /usr/local/bin/hainoflow-auto-deploy.sh
install -m 644 hainoflow-auto-deploy.service hainoflow-auto-deploy.timer /etc/systemd/system/
systemctl daemon-reload
systemctl enable --now hainoflow-auto-deploy.timer
echo "Installé."; systemctl list-timers hainoflow-auto-deploy.timer --no-pager
