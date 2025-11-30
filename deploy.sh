#!/usr/bin/env bash
set -e

echo "======================================================"
echo "🚀 DESPLIEGUE DE CHAT CON AUTOESCALADO"
echo "======================================================"
echo ""

# Verificar que estamos en el directorio correcto
if [ ! -f "docker-compose.prod.yml" ]; then
    echo "❌ Error: docker-compose.prod.yml no encontrado"
    echo "Ejecuta este script desde la raíz del proyecto"
    exit 1
fi

echo "1️⃣  Deteniendo servicios anteriores..."
docker compose -f docker-compose.prod.yml down -v 2>/dev/null || true

echo ""
echo "2️⃣  Construyendo imágenes..."
docker compose -f docker-compose.prod.yml build --no-cache

echo ""
echo "3️⃣  Iniciando servicios..."
docker compose -f docker-compose.prod.yml up -d

echo ""
echo "4️⃣  Esperando que los servicios estén saludables..."
sleep 10

echo ""
echo "5️⃣  Verificando estado de servicios..."
docker compose -f docker-compose.prod.yml ps

echo ""
echo "6️⃣  Haciendo scripts ejecutables..."
chmod +x autoscale.sh stress-test.sh setup-cron.sh

echo ""
echo "======================================================"
echo "✅ DESPLIEGUE COMPLETADO"
echo "======================================================"
echo ""
echo "📊 Estado de servicios:"
docker compose -f docker-compose.prod.yml ps --format "table {{.Name}}\t{{.Status}}\t{{.Ports}}"

echo ""
echo "======================================================"
echo "🎯 SIGUIENTES PASOS"
echo "======================================================"
echo ""
echo "1️⃣  Configurar autoescalado (recomendado: cada 30s):"
echo "   ./setup-cron.sh"
echo ""
echo "2️⃣  Probar la aplicación:"
echo "   http://localhost"
echo ""
echo "3️⃣  Generar carga para probar autoescalado:"
echo "   ./stress-test.sh"
echo ""
echo "4️⃣  Monitorear autoescalado:"
echo "   tail -f /var/log/chat_autoscale.log"
echo ""
echo "5️⃣  Ver estado de réplicas:"
echo "   watch -n 2 'docker compose -f docker-compose.prod.yml ps'"
echo ""
echo "======================================================"