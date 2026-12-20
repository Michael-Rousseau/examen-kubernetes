# À sourcer, pas à exécuter :  source scripts/use-env.sh dev|prod
# Fait pointer kubectl, helm et terraform du shell courant sur le cluster
# d'examen choisi, jamais sur ~/.kube/config qui contient d'autres clusters.

case "$1" in
  dev|prod) ;;
  *) echo "usage : source scripts/use-env.sh dev|prod" >&2; return 1 ;;
esac

export EXAM_ENV="$1"
export KUBECONFIG="$HOME/.kube/exam-$1.yaml"
export SOPS_AGE_KEY_FILE="$HOME/.config/sops/age/exam-$1.agekey"
# Vault via le port-forward de son environnement (8200 dev, 8201 prod).
[ "$1" = dev ] && export VAULT_ADDR="http://127.0.0.1:8200" || export VAULT_ADDR="http://127.0.0.1:8201"
# Le kubectl du PATH (1.30) est trop ancien pour un cluster 1.37 ; minikube
# fournit un kubectl de la bonne version.
alias kubectl="command minikube -p exam-$1 kubectl -- --context exam-$1"

echo "-> environnement $EXAM_ENV (KUBECONFIG=$KUBECONFIG)"
