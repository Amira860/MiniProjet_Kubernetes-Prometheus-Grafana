
#!/bin/bash

echo " Vérification des dépendances..."

if ! command -v kubectl &> /dev/null; then
    echo " kubectl n'est pas installé. Veuillez l'installer pour exécuter ce script."
    exit 1
fi

if ! command -v minikube &> /dev/null; then
    echo " minikube n'est pas installé. Veuillez l'installer pour exécuter ce script."
    exit 1
fi

echo " Toutes les dépendances sont présentes."

# Télécharger l'image Mongo
echo "Téléchargement de l'image Mongo..."
docker run -d \
  --name mongodb \
  -p 27017:27017 \
  mongo

# Vérifier si l'utilisateur est dans le groupe docker
if ! groups $USER | grep -q '\bdocker\b'; then
    echo "Ajout de l'utilisateur $USER au groupe docker..."
    sudo usermod -aG docker $USER
    echo "Vous devez vous déconnecter et vous reconnecter pour appliquer les changements."
    exit 0
fi

##  Démarrage de Minikube si non actif
if ! minikube status | grep -q "host: Running"; then
    echo "  Minikube n'est pas actif. Lancement du cluster Minikube..."
    minikube --memory=4096 start
    echo " Minikube démarré avec succès."
else
    echo " Minikube est déjà en cours d'exécution."
fi

echo "---------------------------------------------------------"


echo ""
echo " Déploiement complet de l'infrastructure Kubernetes..."
echo "========================================================="

## frontend
echo " Déploiement du frontend..."
kubectl apply -f frontend/frontDep.yml
kubectl apply -f frontend/frontSvc.yaml

echo " Frontend déployé avec succès !"
echo "---------------------------------------------------------"

##  Backend 
echo " Déploiement du backend..."
kubectl apply -f backend/backDep.yml
kubectl apply -f backend/backSvc.yml

echo " Backend déployé avec succès !"
echo "---------------------------------------------------------"

##  Mongo
echo " Déploiement de la base de données mongo..."
kubectl apply -f mongo/mangoDep.yaml
kubectl apply -f mongo/mangoSvc.yaml

echo " Mongo déployé avec succès !"
echo "---------------------------------------------------------"

##  Vérification & installation de metrics-server pour HPA
echo " Vérification de la présence de metrics-server..."

if ! kubectl get deployment metrics-server -n kube-system &>/dev/null; then
    echo " metrics-server non trouvé. Installation en cours..."
    kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/components.yaml

    echo " Patch de metrics-server pour permettre l'accès insecure TLS..."
    kubectl patch deployment metrics-server -n kube-system \
      --type='json' \
      -p='[{"op":"add","path":"/spec/template/spec/containers/0/args/-","value":"--kubelet-insecure-tls"}]'

    echo " Attente de la disponibilité de metrics-server ..."
    sleep 10
else
    echo " metrics-server est déjà installé."
fi

echo "---------------------------------------------------------"

##  Prometheus
echo " Déploiement de Prometheus..."
kubectl apply -f Obser/prom/prom.yml

echo " Prometheus déployé avec succès !"
echo "---------------------------------------------------------"

##  Grafana
echo " Déploiement de Grafana..."
kubectl apply -f Obser/graf/graf.yml

echo " Grafana déployé avec succès !"
echo "---------------------------------------------------------"


echo " Veuillez patienter pendant le déploiement des pods..."
echo ""

kubectl get pods -n app
kubectl get pods -n obs

echo "---------------------------------------------------------"
echo " Vérification en cours..."
echo ""

# Fonction de vérification
wait_for_pods_ready() {
  while true; do
    NOT_READY=$(kubectl get pods -n app --no-headers | awk '{print $2}' | grep -v '1/1' || true)
    if [[ -z "$NOT_READY" ]]; then
      break
    fi
    sleep 2
  done
}

# Exécution de l'attente
wait_for_pods_ready

##  Résumé de l'état
echo "------------------------------------------"
echo " Pods déployés :"
kubectl get pods -n app
kubectl get pods -n obs
echo ""
echo "---------------------------------------------------------"
echo " Tous les pods sont en état RUNNING (1/1) !"

echo " Services exposés :"
kubectl get services -n app
kubectl get services -n obs
echo ""

echo " Autoscaling :"
kubectl get hpa -n app
echo ""

##  URLs d'accès via Minikube
echo " Accès aux services via NodePort :"
echo "------------------------------------------"
echo " Backend       → $(minikube service backapp -n app --url)"
echo " Frontend    → $(minikube service frontapp -n app --url)"
echo " Prometheus        → $(minikube service prometheus -n obs --url)"
echo " Grafana           → $(minikube service grafana -n obs --url)"
echo ""
echo "  Pour vous connecter à Grafana, utilisez :"
echo "   - identifiant : admin"
echo "   - mot de passe : admin"
echo ""

echo "🎉 Déploiement terminé avec succès ! Vous pouvez maintenant accéder aux services depuis votre navigateur."

