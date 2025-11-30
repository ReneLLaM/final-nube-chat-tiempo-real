#!/usr/bin/env bash

# Script para generar carga y probar el autoescalado

COMPOSE_FILE="docker-compose.prod.yml"

echo "======================================================"
echo "🔥 GENERADOR DE CARGA PARA TESTING DE AUTOESCALADO"
echo "======================================================"
echo ""

# Detectar comando Docker Compose
if command -v docker &>/dev/null && docker compose version &>/dev/null; then
  DOCKER_COMPOSE="docker compose"
else
  DOCKER_COMPOSE="docker-compose"
fi

echo "Selecciona el servicio a estresar:"
echo "1) Backend (Node.js)"
echo "2) Frontend (Nginx)"
echo "3) Ambos"
echo ""
read -p "Opción [1]: " service_option
service_option=${service_option:-1}

echo ""
echo "Duración del stress test:"
echo "1) 60 segundos"
echo "2) 120 segundos (2 minutos)"
echo "3) 300 segundos (5 minutos)"
echo "4) Personalizado"
echo ""
read -p "Opción [2]: " duration_option
duration_option=${duration_option:-2}

case $duration_option in
    1) DURATION=60 ;;
    2) DURATION=120 ;;
    3) DURATION=300 ;;
    4)
        read -p "Duración en segundos: " DURATION
        ;;
    *) DURATION=120 ;;
esac

echo ""
read -p "¿Cuántas rondas de stress quieres ejecutar? [1]: " ROUNDS
ROUNDS=${ROUNDS:-1}

echo ""
echo "======================================================"
echo "⚡ INICIANDO STRESS TEST"
echo "======================================================"
echo "Duración: ${DURATION} segundos"
echo "Servicio: $(case $service_option in 1) echo 'Backend';; 2) echo 'Frontend';; 3) echo 'Ambos';; esac)"
echo "Rondas: ${ROUNDS}"
echo ""
echo "💡 Abre otra terminal y ejecuta:"
echo "   tail -f /var/log/chat_autoscale.log"
echo ""
echo "O monitorea con:"
echo "   watch -n 1 'docker compose -f docker-compose.prod.yml ps'"
echo ""
echo "Presiona ENTER para comenzar..."
read

stress_backend() {
    local container=$1
    echo "🔥 Estresando backend: $container"
    docker exec -d "$container" stress-ng --cpu 2 --timeout ${DURATION}s --metrics-brief 2>/dev/null || \
    docker exec -d "$container" sh -c "while true; do :; done" &
}

stress_frontend() {
    local container=$1
    echo "🔥 Estresando frontend: $container"
    docker exec -d "$container" stress-ng --cpu 1 --timeout ${DURATION}s --metrics-brief 2>/dev/null || \
    docker exec -d "$container" sh -c "while true; do :; done" &
}

for round in $(seq 1 $ROUNDS); do
    echo ""
    echo "======================================================"
    echo "🔁 RONDA ${round}/${ROUNDS}"
    echo "======================================================"

    if [ "$service_option" == "1" ] || [ "$service_option" == "3" ]; then
        echo "Obteniendo contenedores de backend..."
        BACKEND_CONTAINERS=$($DOCKER_COMPOSE -f "$COMPOSE_FILE" ps -q backend 2>/dev/null)
        
        for container in $BACKEND_CONTAINERS; do
            stress_backend "$container"
        done
        
        echo "✅ Stress iniciado en $(echo "$BACKEND_CONTAINERS" | wc -l) contenedores de backend"
    fi

    if [ "$service_option" == "2" ] || [ "$service_option" == "3" ]; then
        echo "Obteniendo contenedores de frontend..."
        FRONTEND_CONTAINERS=$($DOCKER_COMPOSE -f "$COMPOSE_FILE" ps -q frontend 2>/dev/null)
        
        for container in $FRONTEND_CONTAINERS; do
            stress_frontend "$container"
        done
        
        echo "✅ Stress iniciado en $(echo "$FRONTEND_CONTAINERS" | wc -l) contenedores de frontend"
    fi

    echo ""
    echo "======================================================"
    echo "⏱️  STRESS TEST EN PROGRESO (RONDA ${round}/${ROUNDS})"
    echo "======================================================"
    echo "El test de esta ronda durará ${DURATION} segundos"
    echo "El autoescalado debería activarse en ~30-60 segundos"
    echo ""
    echo "Monitoreando... (Ctrl+C para salir)"
    echo ""

    # Monitoreo en tiempo real
    for i in $(seq 1 $DURATION); do
        if [ $((i % 10)) -eq 0 ]; then
            echo "⏱️  Tiempo transcurrido en esta ronda: ${i}/${DURATION}s"
            
            BACKEND_COUNT=$($DOCKER_COMPOSE -f "$COMPOSE_FILE" ps -q backend 2>/dev/null | wc -l)
            FRONTEND_COUNT=$($DOCKER_COMPOSE -f "$COMPOSE_FILE" ps -q frontend 2>/dev/null | wc -l)
            
            echo "   📊 Backend: $BACKEND_COUNT réplicas | Frontend: $FRONTEND_COUNT réplicas"
            echo ""
        fi
        sleep 1
    done
done

echo ""
echo "======================================================"
echo "✅ STRESS TEST COMPLETADO"
echo "======================================================"
echo ""

# Resumen final
FINAL_BACKEND=$($DOCKER_COMPOSE -f "$COMPOSE_FILE" ps -q backend 2>/dev/null | wc -l)
FINAL_FRONTEND=$($DOCKER_COMPOSE -f "$COMPOSE_FILE" ps -q frontend 2>/dev/null | wc -l)

echo "📊 RESULTADO FINAL:"
echo "   Backend: $FINAL_BACKEND réplicas"
echo "   Frontend: $FINAL_FRONTEND réplicas"
echo ""
echo "💡 El sistema comenzará a reducir réplicas en ~40 segundos"
echo "   una vez que la carga disminuya."
echo ""
echo "Ver estado actual:"
echo "  docker compose -f docker-compose.prod.yml ps"
echo ""