#!/bin/bash
# Mise en ligne automatique de HainoFlow. Lancé par hainoflow-auto-deploy.timer.
# Compare la branche main de GitHub à la version en ligne ; si elle a changé :
# construction -> test à côté -> bascule du seul service hainoflow -> contrôle public
# -> retour à l'image précédente si le contrôle échoue.
# Une version en échec n'est pas retentée (sauf : hainoflow-auto-deploy.sh --retry).
set -u; umask 077
REPO=Julien218/hainoflow-landing
URL=https://hainoflow.jsinnovia.com/
WD=${HF_WD:-/srv/jsinnovia/production-candidate}
STATE=${HF_STATE:-/var/lib/hainoflow-auto-deploy}
LOCK=${HF_LOCK:-/run/jsinnovia-cockpit-deploy.lock}   # même verrou que le Cockpit : compose.json est partagé
PAUSE=${HF_PAUSE:-3}
P=jsinnovia-production-candidate; C=$WD/compose.json; SMOKE=hainoflow-smoke
mkdir -p "$STATE" || exit 1

SHA=$(timeout 30 git ls-remote "https://github.com/$REPO.git" refs/heads/main | cut -f1)
[[ "$SHA" =~ ^[0-9a-f]{40}$ ]] || { echo "GitHub injoignable, nouvel essai plus tard."; exit 0; }
TAG=jsinnovia-hainoflow:${SHA:0:7}
img(){ python3 -c "import json;print(json.load(open('$C'))['services']['hainoflow']['image'])"; }
CUR=$(img) || { echo "service hainoflow introuvable dans compose.json"; exit 1; }
[ "$CUR" = "$TAG" ] && exit 0
if [ "${1:-}" != --retry ] && [ "$(cat "$STATE/echec" 2>/dev/null)" = "$SHA" ]; then exit 0; fi

exec 9>"$LOCK"; flock -n 9 || { echo "Une autre mise en ligne est en cours, nouvel essai plus tard."; exit 0; }
CUR=$(img) || exit 1
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"; docker rm -f $SMOKE >/dev/null 2>&1' EXIT
fail(){ echo "$SHA" > "$STATE/echec"; echo "ECHEC de $TAG : $*. Le site en ligne n'a pas changé ($CUR)."; exit 1; }

echo "Nouvelle version $TAG (en ligne : $CUR)"
# Une panne de réseau n'est pas un défaut de la version : on réessaiera.
curl -fsSL --max-time 120 "https://codeload.github.com/$REPO/tar.gz/$SHA" -o "$T/src.tgz" || { echo "Téléchargement impossible, nouvel essai plus tard."; exit 0; }
mkdir "$T/src" && tar -xzf "$T/src.tgz" -C "$T/src" --strip-components=1 || fail "archive illisible"
docker build -q -t "$TAG" "$T/src" >/dev/null || fail "construction de l'image"
docker rm -f $SMOKE >/dev/null 2>&1
docker run -d --name $SMOKE -p 127.0.0.1:18797:80 "$TAG" >/dev/null || fail "démarrage du test"
sleep "$PAUSE"
curl -fs http://127.0.0.1:18797/ -o "$T/test.html" && cmp -s "$T/test.html" "$T/src/index.html" || fail "la page testée n'est pas la bonne"
for u in $(grep -oE '(src|href)="/[^"/][^"]*"' "$T/src/index.html" | cut -d'"' -f2 | sort -u); do
  curl -fs -o /dev/null "http://127.0.0.1:18797$u" || fail "fichier manquant : $u"
done

setimg(){ python3 - "$C" "$1" <<'PY'
import json,os,shutil,sys
p,t=sys.argv[1:]; d=json.load(open(p)); d['services']['hainoflow']['image']=t
n=p+'.hainoflow'
with open(n,'w') as f: json.dump(d,f,indent=2,ensure_ascii=False); f.write('\n')
shutil.copystat(p,n); s=os.stat(p); os.chown(n,s.st_uid,s.st_gid); os.replace(n,p)
PY
}
up(){ (cd "$WD" && docker compose -p $P -f "$C" up -d --no-deps --no-build hainoflow </dev/null) >/dev/null 2>&1; }
cp -p "$C" "$STATE/compose-$(date -u +%Y%m%dT%H%M%SZ).json" || fail "sauvegarde de compose.json"
setimg "$TAG" || fail "modification de compose.json"
ok=0
if up; then
  for _ in $(seq 1 20); do
    sleep "$PAUSE"
    curl -fsL --max-time 10 "$URL" -o "$T/public.html" && cmp -s "$T/public.html" "$T/src/index.html" && { ok=1; break; }
  done
fi
if [ $ok = 1 ]; then
  rm -f "$STATE/echec"; echo "TERMINE : $TAG est en ligne."
  ls -1t "$STATE"/compose-*.json | tail -n +6 | xargs -r rm -f
else
  echo "$SHA" > "$STATE/echec"; setimg "$CUR"; up
  echo "RETOUR EN ARRIERE : $CUR remis en ligne, $TAG refusé."; exit 1
fi
