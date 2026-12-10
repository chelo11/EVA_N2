#!/usr/bin/env bash
# Abre un tunel SSH para ver Grafana, Kiali y Prometheus de produccion desde tu PC,
# sin exponerlos a Internet (el Security Group solo abre los puertos 22 y 80).
#
# Uso (Git Bash / Linux / macOS):
#   bash scripts/tunel-observabilidad.sh <llave.pem> [ip]
set -euo pipefail

LLAVE="${1:?Uso: tunel-observabilidad.sh <llave.pem> [ip]}"
HOST="${2:-98.89.146.159}"

echo "Grafana:    http://localhost:3000   (Dashboards > EVA_N2 > EVA_N2 · ms-vehiculos)"
echo "Kiali:      http://localhost:20001  (Traffic Graph > namespace vehiculos)"
echo "Prometheus: http://localhost:9090"
echo "Ctrl+C para cerrar el tunel."

ssh -i "$LLAVE" -o ExitOnForwardFailure=yes -o ServerAliveInterval=30 \
  -L 3000:127.0.0.1:3000 -L 20001:127.0.0.1:20001 -L 9090:127.0.0.1:9090 \
  "ubuntu@${HOST}" \
  'pf() { sudo k3s kubectl -n istio-system port-forward "$1" "$2" >/dev/null; }
   pf svc/grafana 3000:3000 & pf svc/kiali 20001:20001 & pf svc/prometheus 9090:9090 & wait'
