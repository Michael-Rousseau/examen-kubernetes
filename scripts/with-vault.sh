#!/bin/sh
# Usage : scripts/with-vault.sh dev|prod <commande...>
# Ouvre un port-forward vers le Vault de l'environnement le temps d'une
# commande (terraform, vault...), puis le referme. Ports distincts par
# environnement : 8200 en dev, 8201 en prod.
set -eu

case "${1:-}" in
  dev) port=8200 ;;
  prod) port=8201 ;;
  *) echo "usage : scripts/with-vault.sh dev|prod <commande...>" >&2; exit 2 ;;
esac
env=$1
shift
scripts_dir=$(dirname "$0")

# Groupe de processus propre au port-forward : minikube lance kubectl en
# sous-processus, tuer minikube seul laisserait le port occupé.
set -m
"$scripts_dir/k" "$env" -n vault port-forward svc/vault "$port:8200" >/dev/null 2>&1 &
forward_pid=$!
set +m
trap 'kill -TERM -- "-$forward_pid" 2>/dev/null || true' EXIT INT TERM

attempts=0
until curl -s -o /dev/null "http://127.0.0.1:$port/v1/sys/health"; do
  attempts=$((attempts + 1))
  if [ "$attempts" -ge 30 ]; then
    echo "Vault injoignable sur le port $port" >&2
    exit 1
  fi
  sleep 1
done

VAULT_ADDR="http://127.0.0.1:$port" "$@"
