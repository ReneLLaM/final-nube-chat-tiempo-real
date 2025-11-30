#!/usr/bin/env bash

# Script para monitorear el autoescalado en tiempo real

echo "======================================================"
echo "📊 MONITOR DE AUTOESCALADO EN TIEMPO REAL"
echo "======================================================"
echo ""
echo "Presiona Ctrl+C para salir"
echo ""
sleep 2

watch -n 2 -c '
echo "╔════════════════════════════════════════════════════════════════╗"
echo "║           ESTADO DE SERVICIOS - $(date +"%H:%M:%S")                  ║"
echo "╚════════════════════════════════════════════════════════════════╝"
echo ""

docker compose -f docker-compose.prod.yml ps --format "table {{.Name}}\t{{.Status}}\t{{.Ports}}" | head -20

echo ""
echo "╔════════════════════════════════════════════════════════════════╗"
echo "║           ESTADÍSTICAS DE CPU Y MEMORIA                       ║"
echo "╚════════════════════════════════════════════════════════════════╝"
echo ""

docker stats --no-stream --format "table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}" | grep -E "backend|frontend|CONTAINER" | head -20

echo ""
echo "╔════════════════════════════════════════════════════════════════╗"
echo "║           ÚLTIMO LOG DE AUTOESCALADO                          ║"
echo "╚════════════════════════════════════════════════════════════════╝"
echo ""

tail -n 5 /var/log/chat_autoscale.log 2>/dev/null || echo "No hay logs aún"
'