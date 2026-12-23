#!/bin/bash
# Teste le script avec de faux docker/git/curl : aucun accès réseau ni serveur.
set -u; HERE=$(cd "$(dirname "$0")/.." && pwd); R=$(mktemp -d); trap 'rm -rf "$R"' EXIT; n=0
A=$(printf 'a%.0s' {1..40}); NEW=jsinnovia-hainoflow:aaaaaaa; OLD=jsinnovia-hainoflow:0ld0000
mkdir "$R/bin"; tar -czf "$R/src.tgz" -C "$HERE/.." --exclude=.git "$(basename "$HERE")"
cat > "$R/bin/git" <<X
#!/bin/bash
[ "\$MODE" = nogit ] && exit 1; echo -e "$A\trefs/heads/main"
X
cat > "$R/bin/docker" <<X
#!/bin/bash
echo "\$*" >> "$R/log"; [ "\$1" = build ] && [ "\$MODE" = build ] && exit 1
if [ "\$2" = -p ] && [ "\$1" = compose ]; then
  c=\$(grep -c "up -d" "$R/log"); [ "\$MODE" = rollback ] && [ \$c -ge 2 ] && exit 1
  [ "\$MODE" = down ] && exit 1
fi; exit 0
X
cat > "$R/bin/curl" <<X
#!/bin/bash
o=/dev/stdout; for ((i=1;i<=\$#;i++)); do [ "\${!i}" = -o ] && { j=\$((i+1)); o=\${!j}; }; case "\${!i}" in http*) u=\${!i};; esac; done
case "\$u" in
 *codeload*) [ "\$MODE" = net ] && exit 1; cp "$R/src.tgz" "\$o";;
 https://hainoflow*) [ "\$MODE" = kill9 ] && { kill -9 \$PPID; exit 1; }; [ "\$MODE" = term ] && { kill -TERM \$PPID; exit 1; }; [ "\$MODE" = public ] || [ "\$MODE" = rollback ] && { echo vieux > "\$o"; exit 0; }; cp "$HERE/index.html" "\$o";;
 *18797/) cp "$HERE/index.html" "\$o";;
 *logo.png) [ "\$MODE" = asset ] && exit 22; exit 0;;
esac
X
chmod +x "$R"/bin/*
run(){ MODE=$1 HF_WD=$R/wd HF_STATE=$R/st HF_LOCK=$R/lock HF_PAUSE=0 PATH="$R/bin:$PATH" bash "$HERE/deploy/hainoflow-auto-deploy.sh" ${2:-} >"$R/out" 2>&1; rc=$?; }
reset(){ rm -rf "$R/wd" "$R/st" "$R/log"; mkdir "$R/wd"; echo "{\"services\":{\"cockpit\":{\"image\":\"cockpit:x\"},\"hainoflow\":{\"image\":\"$OLD\"}}}" > "$R/wd/compose.json"; touch "$R/log"; }
is(){ python3 -c "import json,sys;s=json.load(open('$R/wd/compose.json'))['services'];sys.exit(not(s['hainoflow']['image']=='$1' and s['cockpit']['image']=='cockpit:x'))"; }
t(){ if eval "$2"; then echo "ok   $1"; else echo "RATE $1"; cat "$R/out"; n=1; fi; }
reset; run ok;      t "nouvelle version mise en ligne" '[ $rc = 0 ] && is $NEW && grep -q "up -d --no-deps --no-build hainoflow" $R/log'
: > "$R/log"; run ok; t "déjà à jour : ne fait rien" '[ $rc = 0 ] && [ ! -s $R/log ]'
reset; run nogit;   t "GitHub injoignable : ne fait rien" '[ $rc = 0 ] && is $OLD && [ ! -s $R/log ]'
reset; run net;     t "téléchargement raté : sera retenté" '[ $rc = 0 ] && is $OLD && [ ! -e $R/st/echec ]'
reset; run build;   t "construction ratée : site inchangé" '[ $rc = 1 ] && is $OLD && ! grep -q "up -d" $R/log'
: > "$R/log"; run ok; t "version ratée non retentée" '[ $rc = 0 ] && is $OLD && [ ! -s $R/log ]'
run ok --retry;     t "--retry relance la version ratée" '[ $rc = 0 ] && is $NEW'
reset; run asset;   t "image manquante : site inchangé" '[ $rc = 1 ] && is $OLD'
reset; run public;  t "contrôle public raté : retour arrière" '[ $rc = 1 ] && is $OLD && [ $(grep -c "up -d" $R/log) = 2 ]'
reset; run term;    t "arrêt demandé en pleine bascule : retour arrière" 'is $OLD && [ ! -e $R/st/bascule ] && [ -e $R/st/echec ]'
reset; run kill9;   t "coupure brutale : bascule gardée en mémoire" 'is $NEW && [ -e $R/st/bascule ]'
run ok;             t "  puis réparée au passage suivant" '[ $rc = 0 ] && is $OLD && [ ! -e $R/st/bascule ]'
: > "$R/log"; run ok; t "  puis version non retentée" '[ $rc = 0 ] && is $OLD && [ ! -s $R/log ]'
reset; run rollback; t "retour arrière raté : signalé et gardé" '[ $rc = 1 ] && [ -e $R/st/bascule ] && grep -q RATE $R/out && ! grep -q "remis en ligne" $R/out'
run down;           t "  toujours en panne : on garde" '[ $rc = 1 ] && [ -e $R/st/bascule ]'
run nogit;          t "  réparé ensuite, même sans GitHub" '[ $rc = 0 ] && is $OLD && [ ! -e $R/st/bascule ]'
reset; ( flock 8; run ok; t "Cockpit en cours de mise en ligne : attend" '[ $rc = 0 ] && is $OLD && [ ! -s $R/log ]'; exit $n ) 8>"$R/lock" || n=1
exit $n
