#!/usr/bin/env bash
set -e

# ============================================================================
# Script de Autoescalado para Backend y Frontend
# Basado en métricas de CPU usando Docker Compose
# ============================================================================

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$PROJECT_DIR"

COMPOSE_FILE="docker-compose.prod.yml"
LOG_FILE="/var/log/chat_autoscale.log"
STATE_DIR="/tmp/chat_autoscale"

# Colores para output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Función de logging
log() {
    local level=$1
    shift
    local message="$@"
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    echo -e "${timestamp} [${level}] ${message}" | tee -a "$LOG_FILE"
}

log_info() {
    log "${BLUE}INFO${NC}" "$@"
}

log_success() {
    log "${GREEN}SUCCESS${NC}" "$@"
}

log_warning() {
    log "${YELLOW}WARNING${NC}" "$@"
}

log_error() {
    log "${RED}ERROR${NC}" "$@"
}

# Detectar comando de Docker Compose
if command -v docker &>/dev/null && docker compose version &>/dev/null; then
  DOCKER_COMPOSE="docker compose"
elif command -v docker-compose &>/dev/null; then
  DOCKER_COMPOSE="docker-compose"
else
  log_error "No se encontró docker compose."
  exit 1
fi

log_info "Usando comando: $DOCKER_COMPOSE"

# Verificar archivos necesarios
if [ ! -f "$COMPOSE_FILE" ]; then
  log_error "No se encontró $COMPOSE_FILE"
  exit 1
fi

if [ ! -f "config/autoscale.conf" ]; then
  log_error "No se encontró config/autoscale.conf"
  exit 1
fi

# Cargar configuración
# shellcheck disable=SC1091
source "config/autoscale.conf"

# Configuración por defecto
MIN_BACKEND=${MIN_BACKEND:-1}
MAX_BACKEND=${MAX_BACKEND:-5}
CPU_THRESHOLD_BACKEND=${CPU_THRESHOLD_BACKEND:-70}
SCALE_UP_COOLDOWN_BACKEND=${SCALE_UP_COOLDOWN_BACKEND:-60}
SCALE_DOWN_COOLDOWN_BACKEND=${SCALE_DOWN_COOLDOWN_BACKEND:-180}

MIN_FRONTEND=${MIN_FRONTEND:-1}
MAX_FRONTEND=${MAX_FRONTEND:-3}
CPU_THRESHOLD_FRONTEND=${CPU_THRESHOLD_FRONTEND:-70}
SCALE_UP_COOLDOWN_FRONTEND=${SCALE_UP_COOLDOWN_FRONTEND:-60}
SCALE_DOWN_COOLDOWN_FRONTEND=${SCALE_DOWN_COOLDOWN_FRONTEND:-180}

mkdir -p "$STATE_DIR"

# ============================================================================
# Función principal de escalado
# ============================================================================
scale_service() {
  local service=$1
  local min=$2
  local max=$3
  local threshold=$4
  local up_cd=$5
  local down_cd=$6

  log_info "=========================================="
  log_info "Evaluando servicio: $service"
  log_info "Min: $min, Max: $max, Threshold: $threshold%"

  # Obtener réplicas actuales
  local CURRENT_REPLICAS=$($DOCKER_COMPOSE -f "$COMPOSE_FILE" ps -q "$service" 2>/dev/null | wc -l | tr -d ' ')
  
  if [ "$CURRENT_REPLICAS" -eq 0 ]; then
    log_warning "$service no está corriendo, iniciando servicio..."
    $DOCKER_COMPOSE -f "$COMPOSE_FILE" up -d --scale "$service"="$min" --no-recreate
    log_success "$service iniciado con $min réplicas"
    return
  fi

  log_info "Réplicas actuales de $service: $CURRENT_REPLICAS"

  # Obtener IDs de contenedores
  local CONTAINERS=$($DOCKER_COMPOSE -f "$COMPOSE_FILE" ps -q "$service" 2>/dev/null)
  
  if [ -z "$CONTAINERS" ]; then
    log_warning "No se encontraron contenedores de $service"
    return
  fi

  # Calcular CPU promedio
  local CPU_STATS=$(docker stats --no-stream --format "{{.CPUPerc}}" $CONTAINERS 2>/dev/null | tr -d '%')
  
  if [ -z "$CPU_STATS" ]; then
    log_warning "No se pudieron obtener estadísticas de CPU para $service"
    return
  fi

  local CPU_AVG=$(echo "$CPU_STATS" | awk '{sum+=$1; n+=1} END { if (n>0) printf "%.2f", sum/n; else print 0 }')
  local CPU_INT=$(echo "$CPU_AVG" | awk '{printf "%.0f", $1}')
  
  log_info "CPU promedio: ${CPU_AVG}% (redondeado: ${CPU_INT}%)"

  local NOW=$(date +%s)
  local LAST_UP_FILE="$STATE_DIR/last_scale_up_$service"
  local LAST_DOWN_FILE="$STATE_DIR/last_scale_down_$service"

  local LAST_UP=0
  local LAST_DOWN=0
  [ -f "$LAST_UP_FILE" ] && LAST_UP=$(cat "$LAST_UP_FILE")
  [ -f "$LAST_DOWN_FILE" ] && LAST_DOWN=$(cat "$LAST_DOWN_FILE")

  local TIME_SINCE_UP=$((NOW - LAST_UP))
  local TIME_SINCE_DOWN=$((NOW - LAST_DOWN))

  local CAN_SCALE_UP=0
  local CAN_SCALE_DOWN=0

  if [ "$TIME_SINCE_UP" -ge "$up_cd" ]; then
    CAN_SCALE_UP=1
  else
    log_info "Cooldown de scale-up activo (${TIME_SINCE_UP}s/${up_cd}s)"
  fi

  if [ "$TIME_SINCE_DOWN" -ge "$down_cd" ]; then
    CAN_SCALE_DOWN=1
  else
    log_info "Cooldown de scale-down activo (${TIME_SINCE_DOWN}s/${down_cd}s)"
  fi

  local TARGET_REPLICAS="$CURRENT_REPLICAS"
  local CHANGED=0

  local OTHER_SERVICE=""
  if [ "$service" = "backend" ]; then
    OTHER_SERVICE="frontend"
  elif [ "$service" = "frontend" ]; then
    OTHER_SERVICE="backend"
  fi

  local OTHER_CURRENT=0
  if [ -n "$OTHER_SERVICE" ]; then
    OTHER_CURRENT=$($DOCKER_COMPOSE -f "$COMPOSE_FILE" ps -q "$OTHER_SERVICE" 2>/dev/null | wc -l | tr -d ' ')
  fi
  
  # ========== ESCALAR HACIA ARRIBA ==========
  if [ "$CPU_INT" -gt "$threshold" ] && [ "$CURRENT_REPLICAS" -lt "$max" ] && [ "$CAN_SCALE_UP" -eq 1 ]; then
    TARGET_REPLICAS=$((CURRENT_REPLICAS + 1))
    log_warning "⬆️  CPU (${CPU_AVG}%) > ${threshold}%. Escalando a ${TARGET_REPLICAS} réplicas"
    
    local SCALE_ARGS=("-f" "$COMPOSE_FILE" up -d --scale "$service"="$TARGET_REPLICAS" --no-recreate)
    if [ -n "$OTHER_SERVICE" ] && [ "$OTHER_CURRENT" -gt 0 ]; then
      SCALE_ARGS=("-f" "$COMPOSE_FILE" up -d --scale "$service"="$TARGET_REPLICAS" --scale "$OTHER_SERVICE"="$OTHER_CURRENT" --no-recreate)
    fi

    $DOCKER_COMPOSE "${SCALE_ARGS[@]}"
    
    if [ $? -eq 0 ]; then
      echo "$NOW" > "$LAST_UP_FILE"
      log_success "✅ $service escalado exitosamente a $TARGET_REPLICAS réplicas"
      CHANGED=1
      
      # Esperar a que los contenedores estén listos
      sleep 3
      
      # Verificar nuevas réplicas
      local NEW_COUNT=$($DOCKER_COMPOSE -f "$COMPOSE_FILE" ps -q "$service" 2>/dev/null | wc -l | tr -d ' ')
      log_info "Réplicas después del escalado: $NEW_COUNT"
    else
      log_error "❌ Error al escalar $service"
    fi
  fi

  # ========== ESCALAR HACIA ABAJO ==========
  local LOW_THRESHOLD=$((threshold / 2))
  if [ "$CHANGED" -eq 0 ] && [ "$CPU_INT" -lt "$LOW_THRESHOLD" ] && [ "$CURRENT_REPLICAS" -gt "$min" ] && [ "$CAN_SCALE_DOWN" -eq 1 ]; then
    TARGET_REPLICAS=$((CURRENT_REPLICAS - 1))
    log_warning "⬇️  CPU (${CPU_AVG}%) < ${LOW_THRESHOLD}%. Reduciendo a ${TARGET_REPLICAS} réplicas"
    
    local SCALE_ARGS=("-f" "$COMPOSE_FILE" up -d --scale "$service"="$TARGET_REPLICAS" --no-recreate)
    if [ -n "$OTHER_SERVICE" ] && [ "$OTHER_CURRENT" -gt 0 ]; then
      SCALE_ARGS=("-f" "$COMPOSE_FILE" up -d --scale "$service"="$TARGET_REPLICAS" --scale "$OTHER_SERVICE"="$OTHER_CURRENT" --no-recreate)
    fi

    $DOCKER_COMPOSE "${SCALE_ARGS[@]}"
    
    if [ $? -eq 0 ]; then
      echo "$NOW" > "$LAST_DOWN_FILE"
      log_success "✅ $service reducido exitosamente a $TARGET_REPLICAS réplicas"
      CHANGED=1
      
      sleep 2
      
      local NEW_COUNT=$($DOCKER_COMPOSE -f "$COMPOSE_FILE" ps -q "$service" 2>/dev/null | wc -l | tr -d ' ')
      log_info "Réplicas después de la reducción: $NEW_COUNT"
    else
      log_error "❌ Error al reducir $service"
    fi
  fi

  # ========== SIN CAMBIOS ==========
  if [ "$CHANGED" -eq 0 ]; then
    log_info "✓ Sin cambios necesarios para $service"
    log_info "  Réplicas: $CURRENT_REPLICAS, CPU: ${CPU_AVG}%, Umbral: ${threshold}%"
  fi
  
  log_info "=========================================="
}

# ============================================================================
# Ejecución principal
# ============================================================================

log_info ""
log_info "╔════════════════════════════════════════════════════════════╗"
log_info "║         INICIANDO CICLO DE AUTOESCALADO                   ║"
log_info "║  $(date '+%Y-%m-%d %H:%M:%S')                                    ║"
log_info "╚════════════════════════════════════════════════════════════╝"
log_info ""

# Verificar que los servicios estén corriendo
log_info "Verificando estado de servicios..."
BACKEND_STATUS=$($DOCKER_COMPOSE -f "$COMPOSE_FILE" ps backend 2>/dev/null | grep -c "Up" || echo "0")
FRONTEND_STATUS=$($DOCKER_COMPOSE -f "$COMPOSE_FILE" ps frontend 2>/dev/null | grep -c "Up" || echo "0")

log_info "Backend corriendo: $BACKEND_STATUS contenedores"
log_info "Frontend corriendo: $FRONTEND_STATUS contenedores"
log_info ""

# Escalar servicios
scale_service "backend" "$MIN_BACKEND" "$MAX_BACKEND" "$CPU_THRESHOLD_BACKEND" "$SCALE_UP_COOLDOWN_BACKEND" "$SCALE_DOWN_COOLDOWN_BACKEND"
echo ""
scale_service "frontend" "$MIN_FRONTEND" "$MAX_FRONTEND" "$CPU_THRESHOLD_FRONTEND" "$SCALE_UP_COOLDOWN_FRONTEND" "$SCALE_DOWN_COOLDOWN_FRONTEND"

log_info ""
log_info "╔════════════════════════════════════════════════════════════╗"
log_info "║         CICLO DE AUTOESCALADO COMPLETADO                  ║"
log_info "╚════════════════════════════════════════════════════════════╝"
log_info ""

# Mostrar resumen final
log_info "RESUMEN FINAL:"
FINAL_BACKEND=$($DOCKER_COMPOSE -f "$COMPOSE_FILE" ps -q backend 2>/dev/null | wc -l | tr -d ' ')
FINAL_FRONTEND=$($DOCKER_COMPOSE -f "$COMPOSE_FILE" ps -q frontend 2>/dev/null | wc -l | tr -d ' ')
log_info "  Backend: $FINAL_BACKEND réplicas"
log_info "  Frontend: $FINAL_FRONTEND réplicas"
log_info ""

exit 0