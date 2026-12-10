#!/usr/bin/env bash
# Instala la observabilidad del nodo de PRODUCCION (k3s en AWS EC2). Idempotente.
#   1. Istio 1.32.1 en modo ambient (istioctl verificado por checksum) + politicas de red
#   2. Prometheus, Grafana (dashboard EVA_N2) y Kiali
#   3. AWS CloudWatch: Fluent Bit (logs), sonda (metricas), metric filter, alarmas y dashboard
#
# Requisitos: infra/setup-ec2.sh ya ejecutado y la instancia con el rol LabInstanceProfile.
# Uso (en la instancia, con el repositorio copiado):
#   bash infra/setup-observabilidad.sh
#   ALERTA_EMAIL=correo@dominio bash infra/setup-observabilidad.sh   # + aviso por correo (SNS)
set -euo pipefail

ISTIO_VERSION="${ISTIO_VERSION:-1.32.1}"
REGION="${AWS_REGION:-us-east-1}"
RAIZ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OBS="$RAIZ/infra/observabilidad"
KUBECONFIG_K3S=/etc/rancher/k3s/k3s.yaml
DASHBOARD=EVA_N2-ms-vehiculos
GRUPO_LOGS=/eva-n2/vehiculos
ALARMAS=(eva2-api-no-disponible eva2-errores-aplicacion eva2-memoria-alta eva2-cpu-alta)

kc() { sudo k3s kubectl "$@"; }
# Los comandos de AWS se ejecutan dentro del pod de la sonda (usa el rol de la instancia)
aws_cw() { kc -n observabilidad exec -i deploy/sonda-cloudwatch -- aws --region "$REGION" "$@"; }
paso() { echo; echo "== $*"; }

paso "0/6 Verificaciones previas"
kc get nodes >/dev/null || { echo "❌ k3s no responde: ejecuta antes infra/setup-ec2.sh"; exit 1; }
TOKEN=$(curl -fs -X PUT http://169.254.169.254/latest/api/token -H "X-aws-ec2-metadata-token-ttl-seconds: 300")
imds() { curl -fs -H "X-aws-ec2-metadata-token: $TOKEN" "http://169.254.169.254/latest/meta-data/$1"; }
ROL=$(imds iam/security-credentials/ || true)
if [[ -z "$ROL" ]]; then
  echo "❌ La instancia no tiene rol de IAM: asigna LabInstanceProfile (Acciones → Seguridad → Modificar rol de IAM)"
  exit 1
fi
INSTANCE_ID=$(imds instance-id)
echo "Rol de IAM: $ROL · Instancia: $INSTANCE_ID"
free -m | sed -n '1,2p'

paso "1/6 istioctl $ISTIO_VERSION"
if ! istioctl version --remote=false 2>/dev/null | grep -q "$ISTIO_VERSION"; then
  TMP=$(mktemp -d)
  ARCHIVO="istioctl-${ISTIO_VERSION}-linux-amd64.tar.gz"
  URL="https://github.com/istio/istio/releases/download/${ISTIO_VERSION}"
  curl -fsSL -o "$TMP/$ARCHIVO" "$URL/$ARCHIVO"
  curl -fsSL -o "$TMP/$ARCHIVO.sha256" "$URL/$ARCHIVO.sha256"
  (cd "$TMP" && sha256sum -c "$ARCHIVO.sha256")
  tar -xzf "$TMP/$ARCHIVO" -C "$TMP"
  sudo install -m 755 "$TMP/istioctl" /usr/local/bin/istioctl
  rm -rf "$TMP"
fi
istioctl version --remote=false

paso "2/6 Istio en modo ambient + politicas de red"
sudo istioctl install --kubeconfig "$KUBECONFIG_K3S" -y -f "$OBS/istio/istio-ambient.yaml"
kc -n istio-system rollout status deploy/istiod --timeout=300s
kc -n istio-system rollout status ds/istio-cni-node --timeout=300s
kc -n istio-system rollout status ds/ztunnel --timeout=300s
kc create namespace vehiculos --dry-run=client -o yaml | kc apply -f - >/dev/null
kc label namespace vehiculos istio.io/dataplane-mode=ambient --overwrite
kc apply -f "$OBS/istio/politicas.yaml"

paso "3/6 Prometheus, Grafana y Kiali"
kc apply -k "$OBS/addons"
kc -n istio-system rollout restart deploy/grafana   # toma las fuentes de datos y el dashboard EVA_N2
for d in prometheus grafana kiali; do
  kc -n istio-system rollout status "deploy/$d" --timeout=300s
done

paso "4/6 CloudWatch: Fluent Bit (logs) y sonda (metricas)"
kc apply -k "$OBS/cloudwatch"
kc -n observabilidad rollout status ds/fluent-bit --timeout=180s
kc -n observabilidad rollout status deploy/sonda-cloudwatch --timeout=180s

paso "5/6 CloudWatch: grupo de logs, metric filter y alarmas"
aws_cw logs create-log-group --log-group-name "$GRUPO_LOGS" 2>/dev/null || true
aws_cw logs put-retention-policy --log-group-name "$GRUPO_LOGS" --retention-in-days 7
aws_cw logs put-metric-filter --log-group-name "$GRUPO_LOGS" --filter-name errores-aplicacion \
  --filter-pattern '"ERROR"' \
  --metric-transformations metricName=ErroresAplicacion,metricNamespace=EVA_N2/ms-vehiculos,metricValue=1,defaultValue=0

ACCIONES=()
if [[ -n "${ALERTA_EMAIL:-}" ]]; then
  TOPIC=$(aws_cw sns create-topic --name eva2-alertas --query TopicArn --output text)
  aws_cw sns subscribe --topic-arn "$TOPIC" --protocol email --notification-endpoint "$ALERTA_EMAIL" >/dev/null
  echo "Alertas por correo a $ALERTA_EMAIL (hay que confirmar la suscripcion desde el correo)"
  ACCIONES=(--alarm-actions "$TOPIC" --ok-actions "$TOPIC")
fi
alarma() { aws_cw cloudwatch put-metric-alarm "$@" "${ACCIONES[@]}"; }

alarma --alarm-name eva2-api-no-disponible \
  --alarm-description "La API no responde su health check (2 de los ultimos 3 minutos)" \
  --namespace EVA_N2/ms-vehiculos --metric-name Disponibilidad --statistic Minimum --period 60 \
  --evaluation-periods 3 --datapoints-to-alarm 2 --threshold 1 --comparison-operator LessThanThreshold \
  --treat-missing-data breaching
alarma --alarm-name eva2-errores-aplicacion \
  --alarm-description "5 o mas errores en los logs de la API en 5 minutos" \
  --namespace EVA_N2/ms-vehiculos --metric-name ErroresAplicacion --statistic Sum --period 300 \
  --evaluation-periods 1 --threshold 5 --comparison-operator GreaterThanOrEqualToThreshold \
  --treat-missing-data notBreaching
alarma --alarm-name eva2-memoria-alta \
  --alarm-description "Memoria del nodo sobre 90% (3 de los ultimos 5 minutos)" \
  --namespace EVA_N2/ms-vehiculos --metric-name MemoriaNodoPct --statistic Average --period 60 \
  --evaluation-periods 5 --datapoints-to-alarm 3 --threshold 90 --comparison-operator GreaterThanThreshold \
  --treat-missing-data missing
alarma --alarm-name eva2-cpu-alta \
  --alarm-description "CPU de la instancia sobre 80% durante 10 minutos" \
  --namespace AWS/EC2 --metric-name CPUUtilization --dimensions "Name=InstanceId,Value=$INSTANCE_ID" \
  --statistic Average --period 300 --evaluation-periods 2 --threshold 80 \
  --comparison-operator GreaterThanThreshold --treat-missing-data missing

paso "6/6 CloudWatch: dashboard $DASHBOARD"
CUENTA=$(aws_cw sts get-caller-identity --query Account --output text | tr -d '\r')
ARNS=""
for a in "${ALARMAS[@]}"; do ARNS+="\"arn:aws:cloudwatch:${REGION}:${CUENTA}:alarm:${a}\","; done
ARNS="${ARNS%,}"
sed -e "s/__REGION__/${REGION}/g" -e "s/__INSTANCE_ID__/${INSTANCE_ID}/g" -e "s|\"__ALARM_ARNS__\"|${ARNS}|" \
    "$OBS/cloudwatch/dashboard.json" \
  | kc -n observabilidad exec -i deploy/sonda-cloudwatch -- \
      sh -c "aws cloudwatch put-dashboard --region ${REGION} --dashboard-name ${DASHBOARD} --dashboard-body \"\$(cat)\""

echo
echo "✅ Observabilidad instalada"
kc get pods -n istio-system -o wide
kc get pods -n observabilidad -o wide
free -m | sed -n '1,2p'
echo "Dashboard de CloudWatch: https://${REGION}.console.aws.amazon.com/cloudwatch/home?region=${REGION}#dashboards/dashboard/${DASHBOARD}"
echo "Grafana, Kiali y Prometheus: bash scripts/tunel-observabilidad.sh (desde tu PC)"
