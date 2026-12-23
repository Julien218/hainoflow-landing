# HainoFlow — Landing page publique

Landing statique de HainoFlow by JS-Innov.IA — https://hainoflow.jsinnovia.com

- `index.html` : la page ; `site/` : images servies sous `/brand/`, manifeste, robots, sitemap
- Conteneur : `nginx:alpine` (Dockerfile)
- Hébergement : serveur IONOS (Docker Compose, service `hainoflow`). Railway n'est plus utilisé.

## Mise en ligne automatique

Toutes les 5 minutes, le serveur regarde la branche `main`. Si elle a changé, il construit la page, la teste à côté, bascule le seul service `hainoflow`, contrôle le site public et **remet l'ancienne version si le contrôle échoue**. Aucun secret ni clé SSH n'est nécessaire : le dépôt est public et c'est le serveur qui vient lire GitHub. Tout ce qui est fusionné dans `main` part donc en ligne.

Installation, une seule fois, en root, depuis une copie du dépôt : `bash deploy/install.sh`

| Besoin | Commande sur le serveur |
|---|---|
| Voir ce qui s'est passé | `journalctl -u hainoflow-auto-deploy -n 30` |
| Mettre en ligne tout de suite | `systemctl start hainoflow-auto-deploy` |
| Relancer une version refusée | `hainoflow-auto-deploy.sh --retry` |
| Désactiver | `systemctl disable --now hainoflow-auto-deploy.timer` |

Une modification de `deploy/` n'est prise en compte qu'après une nouvelle installation. Tests : `bash tests/auto-deploy.sh`

⚠️ Ne pas utiliser « Deploy » dans Coolify pour ce service : il relancerait une ancienne version.

## Règles

- Ne jamais placer de secret dans ce dépôt ou dans la landing.
- Ne jamais modifier les enregistrements e-mail du domaine (MX, SPF, DKIM, DMARC).
- Produit : JS-Innov.IA — HainoFlow. Ne pas mélanger avec d'autres produits.
