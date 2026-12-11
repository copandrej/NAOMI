#!/bin/bash
set -e
# Needs docker, kind, kubectl and helm. Tested with kind v0.33.0 (Kubernetes 1.37)


# delete existing cluster if exists
if kind get clusters 2>/dev/null | grep -q "naomi-kind"; then
  echo "Kind cluster 'naomi-kind' already exists. Deleting it..."
  kind delete cluster --name naomi-kind
fi


# Create Kind cluster with all necessary NodePort mappings
kind create cluster --name naomi-kind --config=- <<EOF
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
nodes:
- role: control-plane
  extraPortMappings:
  # Minio
  - containerPort: 30085
    hostPort: 30085
    protocol: TCP
    listenAddress: "0.0.0.0"
  - containerPort: 30090
    hostPort: 30090
    protocol: TCP
    listenAddress: "0.0.0.0"
  # MLFlow
  - containerPort: 31007
    hostPort: 31007
    protocol: TCP
    listenAddress: "0.0.0.0"
  # Ray
  - containerPort: 30001
    hostPort: 30001
    protocol: TCP
    listenAddress: "0.0.0.0"
  - containerPort: 30265
    hostPort: 30265
    protocol: TCP
    listenAddress: "0.0.0.0"
  - containerPort: 30003
    hostPort: 30003
    protocol: TCP
    listenAddress: "0.0.0.0"
  # Prometheus/Grafana
  - containerPort: 30000
    hostPort: 30000
    protocol: TCP
    listenAddress: "0.0.0.0"
  - containerPort: 30002
    hostPort: 30002
    protocol: TCP
    listenAddress: "0.0.0.0"
  # NAOMI MCP Server
  - containerPort: 31008
    hostPort: 31008
    protocol: TCP
    listenAddress: "0.0.0.0"
  # NAOMI Agent
  - containerPort: 31009
    hostPort: 31009
    protocol: TCP
    listenAddress: "0.0.0.0"
  # Flyte
  - containerPort: 31081
    hostPort: 31081
    protocol: TCP
    listenAddress: "0.0.0.0"
  - containerPort: 31082
    hostPort: 31082
    protocol: TCP
    listenAddress: "0.0.0.0"
  - containerPort: 31083
    hostPort: 31083
    protocol: TCP
    listenAddress: "0.0.0.0"
EOF


# Storage name overwrite for kind 
kubectl apply -f - <<EOF
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: microk8s-hostpath
provisioner: rancher.io/local-path
volumeBindingMode: WaitForFirstConsumer
reclaimPolicy: Delete
EOF


# Prepare NAOMI values
HOST_IP=$(hostname -I | awk '{print $1}')
cat <<EOF > values-kind.yaml
general:
  ip: "$HOST_IP"

workerGroups:
  amdGroup:
    replicas: 1
    minReplicas: 1
    maxReplicas: 1
    rayStartParams:
      numCpus: "1"
    container:
      resources:
        limits:
          cpu: "1"
          memory: "4G"
        requests:
          cpu: "1"
          memory: "4G"


flyte-binary:
  configuration:
    storage:
      providerConfig:
        s3:
          endpoint: "http://$HOST_IP:30085"
    inline:
      plugins:
        k8s:
          default-env-vars:
            - FLYTE_AWS_ENDPOINT: "http://$HOST_IP:30085"
            - FLYTE_AWS_ACCESS_KEY_ID: "minio"
            - FLYTE_AWS_SECRET_ACCESS_KEY: "miniostorage"
            - RAY_AUTH_MODE: "disabled"
            - MLFLOW_TRACKING_URI: "http://{{ .Release.Name }}-mlflow-tracking.{{ .Release.Namespace }}.svc.cluster.local"
            - RAY_ADDRESS: "ray://ray-serve-head-svc.{{ .Release.Namespace }}.svc.cluster.local:10001"
            - AWS_ENDPOINT_URL: "http://{{ .Release.Name }}-minio.{{ .Release.Namespace }}.svc.cluster.local:9000"
            - AWS_ACCESS_KEY_ID: "minio"
            - AWS_SECRET_ACCESS_KEY: "miniostorage"
            - NAOMI_SERVE_URL: "http://ray-serve-head-svc.{{ .Release.Namespace }}.svc.cluster.local:8000"

minio:
  enabled: true

naomiMcp:
  enabled: true

# Uncomment to deploy the NAOMI agent (needs an OpenAI-compatible LLM endpoint)
#naomiAgent:
#  enabled: true
#  baseUrl: "http://<LLM-HOST>:11434/v1"
#  model: "qwen3.5:9b-64k"
#  contextWindow: 65536
     
kube-prometheus-stack:
  enabled: true
  grafana:
    grafana.ini:
      auth.anonymous:
        enabled: true
EOF

# Install NAOMI-0.6.3 with a Helm command in a namespace called "project"
helm repo add naomi_charts https://copandrej.github.io/NAOMI/
helm repo update
helm install naomi naomi_charts/NAOMI --version 0.6.3 --values values-kind.yaml -n project --create-namespace

rm values-kind.yaml
echo "✅ NAOMI deployment is in progress. This will take a few minutes. You can check the status of the pods with: kubectl get pods -n project -w"
echo "Dashboards are available at:"
echo "Ray: http://$HOST_IP:30265/"
echo "Flyte: http://$HOST_IP:31082/console"
echo "MinIO: http://$HOST_IP:30090/"
echo "Grafana: http://$HOST_IP:30000/"
echo "MLflow: http://$HOST_IP:31007/#/models"
echo "NAOMI MCP: http://$HOST_IP:31008/mcp"
echo "NAOMI Agent (if enabled): http://$HOST_IP:31009/"
