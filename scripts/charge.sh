#!/usr/bin/env bash
# Génère du trafic sur le site : un pod « charge » demande la page d'accueil du front en boucle.
# Ctrl+C pour arrêter : le pod est alors supprimé.
set -euo pipefail
NS=cours

arreter() {
  echo
  echo "Arrêt de la charge…"
  kubectl -n "$NS" delete pod charge --ignore-not-found --wait=false >/dev/null
  exit "${1:-0}"
}

# Un pod « charge » resté d'un essai précédent ? On repart de zéro.
kubectl -n "$NS" delete pod charge --ignore-not-found --wait=true >/dev/null

trap arreter INT TERM
kubectl -n "$NS" run charge --image=busybox:1.37 --restart=Never -- \
  sh -c 'while true; do wget -q -O /dev/null http://front:3000/ || sleep 1; done' >/dev/null

echo "Démarrage du pod charge…"
if ! kubectl -n "$NS" wait --for=condition=Ready pod/charge --timeout=120s >/dev/null; then
  echo "Le pod charge n'a pas démarré en 2 minutes : kubectl -n $NS describe pod charge" >&2
  arreter 1
fi
echo "Charge en cours sur http://front:3000/ (depuis l'intérieur du cluster)."
echo "Regardez Grafana : la courbe CPU du front monte en 1 à 2 minutes. Ctrl+C pour arrêter."
debut=$SECONDS
while true; do
  sleep 10
  printf '\r  en cours depuis %3d s' $((SECONDS - debut))
done
