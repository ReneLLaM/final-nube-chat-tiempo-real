#!/usr/bin/env bash

# Script para configurar el cron job de autoescalado RÁPIDO

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
AUTOSCALE_SCRIPT="$SCRIPT_DIR/autoscale.sh"

# Verificar que el script existe
if [ ! -f "$AUTOSCALE_SCRIPT" ]; then
    echo "Error: No se encontró autoscale.sh en $AUTOSCALE_SCRIPT"
    exit 1
fi

# Hacer el script ejecutable
chmod +x "$AUTOSCALE_SCRIPT"

# Crear archivo de log si no existe
sudo touch /var/log/chat_autoscale.log
sudo chmod 666 /var/log/chat_autoscale.log

echo "======================================================"
echo "🚀 CONFIGURANDO AUTOESCALADO ULTRA RÁPIDO"
echo "======================================================"
echo ""

# Eliminar cronjobs anteriores relacionados con autoscale
crontab -l 2>/dev/null | grep -v "$AUTOSCALE_SCRIPT" | crontab - 2>/dev/null || true

# OPCIÓN 1: Ejecutar cada 30 segundos (MUY RÁPIDO - RECOMENDADO PARA DEMOS)
echo "Selecciona la frecuencia de autoescalado:"
echo "1) Cada 30 segundos (ULTRA RÁPIDO - Para demos/pruebas)"
echo "2) Cada 1 minuto (RÁPIDO)"
echo "3) Cada 2 minutos (NORMAL)"
echo ""
read -p "Opción [1]: " option
option=${option:-1}

case $option in
    1)
        # Ejecutar cada 30 segundos usando dos entradas de cron
        CRON_ENTRY_1="* * * * * $AUTOSCALE_SCRIPT >> /var/log/chat_autoscale.log 2>&1"
        CRON_ENTRY_2="* * * * * sleep 30; $AUTOSCALE_SCRIPT >> /var/log/chat_autoscale.log 2>&1"
        
        (crontab -l 2>/dev/null; echo "$CRON_ENTRY_1"; echo "$CRON_ENTRY_2") | crontab -
        
        echo "✅ Cron job configurado: CADA 30 SEGUNDOS"
        ;;
    2)
        CRON_ENTRY="* * * * * $AUTOSCALE_SCRIPT >> /var/log/chat_autoscale.log 2>&1"
        (crontab -l 2>/dev/null; echo "$CRON_ENTRY") | crontab -
        echo "✅ Cron job configurado: CADA 1 MINUTO"
        ;;
    3)
        CRON_ENTRY="*/2 * * * * $AUTOSCALE_SCRIPT >> /var/log/chat_autoscale.log 2>&1"
        (crontab -l 2>/dev/null; echo "$CRON_ENTRY") | crontab -
        echo "✅ Cron job configurado: CADA 2 MINUTOS"
        ;;
    *)
        echo "❌ Opción inválida"
        exit 1
        ;;
esac

echo ""
echo "======================================================"
echo "📊 INFORMACIÓN"
echo "======================================================"
echo "📝 Logs: /var/log/chat_autoscale.log"
echo "⚙️  Configuración: config/autoscale.conf"
echo ""
echo "======================================================"
echo "🛠️  COMANDOS ÚTILES"
echo "======================================================"
echo "Ver logs en tiempo real:"
echo "  tail -f /var/log/chat_autoscale.log"
echo ""
echo "Ver cron jobs activos:"
echo "  crontab -l"
echo ""
echo "Ejecutar manualmente:"
echo "  $AUTOSCALE_SCRIPT"
echo ""
echo "Detener autoescalado (eliminar cron):"
echo "  crontab -r"
echo ""
echo "======================================================"