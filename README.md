# 🚀 Chat en Tiempo Real con Autoescalado

Aplicación de chat en tiempo real con balanceo de carga automático y escalado horizontal basado en métricas de CPU.

## 📋 Características

- ✅ Chat en tiempo real con Socket.IO
- ✅ Múltiples salas de chat
- ✅ Autenticación JWT
- ✅ Autoescalado automático de backend y frontend
- ✅ Balanceo de carga con Nginx
- ✅ Persistencia con PostgreSQL
- ✅ Sincronización entre instancias con Redis
- ✅ Visualización de servidor activo en tiempo real

## 🏗️ Arquitectura
```
┌─────────────┐
│   Nginx     │ ← Balanceador de Carga
│ (Port 80)   │
└──────┬──────┘
       │
       ├──────────────┬──────────────┐
       │              │              │
┌──────▼─────┐ ┌─────▼──────┐ ┌────▼───────┐
│ Frontend 1 │ │Frontend 2  │ │Frontend N  │
└──────┬─────┘ └─────┬──────┘ └────┬───────┘
       │              │              │
       └──────────────┼──────────────┘
                      │
       ┌──────────────┼──────────────┐
       │              │              │
┌──────▼─────┐ ┌─────▼──────┐ ┌────▼───────┐
│ Backend 1  │ │ Backend 2  │ │ Backend N  │
│ (Node.js)  │ │ (Node.js)  │ │ (Node.js)  │
└──────┬─────┘ └─────┬──────┘ └────┬───────┘
       │              │              │
       └──────────────┴──────────────┘
                      │
       ┌──────────────┴──────────────┐
       │                             │
┌──────▼─────┐              ┌───────▼────┐
│ PostgreSQL │              │   Redis    │
│   (BD)     │              │  (Sync)    │
└────────────┘              └────────────┘
```

## 🧩 Modos de ejecución (Desarrollo vs Producción)

### 🔧 Modo Desarrollo (local)

Pensado para probar rápido el chat en tu máquina sin todo el stack de autoescalado completo.

- Usa el archivo `docker-compose.yml` (backend + frontend + PostgreSQL).
- No incluye Nginx como balanceador ni Redis para autoescalado.

Pasos básicos:

```bash
# Levantar entorno de desarrollo (desde la raíz del proyecto)
docker compose up

# Si tu sistema todavía usa el binario antiguo:
# docker-compose up

# Frontend:  http://localhost:3001
# Backend:   http://localhost:3000
```

Cuando edites código en `backend/` o `frontend/`, puede que necesites reiniciar el contenedor afectado para aplicar cambios.

### 🏭 Modo Producción (autoescalado)

Pensado para servidor / nube, con Nginx, Redis, múltiples réplicas y autoescalado por CPU.

- Usa `docker-compose.prod.yml` + Nginx + Redis + scripts (`deploy.sh`, `autoscale.sh`, `setup-cron.sh`, `watch-scaling.sh`, `stress-test.sh`).
- Sigue los pasos de la sección siguiente:

👉 Ver más abajo: **"🚀 Despliegue en Producción"** para el flujo completo de producción.

## 🚀 Despliegue en Producción

### 1. **Preparar el entorno**
```bash
# Clonar o copiar todos los archivos del proyecto
cd /path/to/proyecto

# Verificar estructura de directorios
ls -la
# Debes ver: backend/, frontend/, nginx/, config/, docker-compose.prod.yml, autoscale.sh, etc.
```

### 2. **Configurar variables de entorno**
```bash
# Editar .env y cambiar JWT_SECRET
nano .env

# IMPORTANTE: Cambiar esta línea:
# JWT_SECRET=tu_secreto_ALEATORIO_y_MUY_seguro_aqui_123456789
```

### 3. **Dar permisos a scripts**
```bash
chmod +x autoscale.sh
chmod +x setup-cron.sh
```

### 4. **Iniciar servicios**
```bash
# Construir e iniciar servicios
docker compose -f docker-compose.prod.yml up -d --build

# Verificar que todo esté corriendo
docker compose -f docker-compose.prod.yml ps
```

Deberías ver:
```
NAME                IMAGE                     STATUS
chat_nginx          nginx:alpine              Up
chat_postgres       postgres:15-alpine        Up (healthy)
chat_redis          redis:7-alpine            Up (healthy)
proyecto-backend-1  proyecto-backend          Up
proyecto-frontend-1 proyecto-frontend         Up
```

### 5. **Configurar autoescalado**
```bash
# Opción A: Ejecutar manualmente cuando necesites
./autoscale.sh

# Opción B: Configurar cron para ejecución automática cada 2 minutos
./setup-cron.sh

# Verificar que el cron está activo
crontab -l
```

### 6. **Ver logs de autoescalado**
```bash
# Ver logs en tiempo real
tail -f /var/log/chat_autoscale.log

# Ver últimas 100 líneas
tail -n 100 /var/log/chat_autoscale.log
```

## 📊 Monitoreo

### Ver estado de servicios
```bash
# Ver servicios corriendo
docker compose -f docker-compose.prod.yml ps

# Ver logs de backend
docker compose -f docker-compose.prod.yml logs -f backend

# Ver logs de frontend
docker compose -f docker-compose.prod.yml logs -f frontend

# Ver logs de nginx
docker compose -f docker-compose.prod.yml logs -f nginx
```

### Ver métricas en tiempo real
```bash
# CPU y memoria de todos los contenedores
docker stats

# Solo backend
docker stats $(docker compose -f docker-compose.prod.yml ps -q backend)
```

## 🧪 Probar el Autoescalado

### Generar carga en el backend
```bash
# Conectar a un contenedor backend
docker exec -it $(docker compose -f docker-compose.prod.yml ps -q backend | head -1) sh

# Generar carga de CPU (stress-ng ya está instalado)
stress-ng --cpu 2 --timeout 120s --metrics-brief

# Salir
exit
```

### Observar el escalado
```bash
# En otra terminal, observa los logs
tail -f /var/log/chat_autoscale.log

# Y el número de réplicas
watch -n 2 "docker compose -f docker-compose.prod.yml ps"
```

## 🔧 Escalado Manual
```bash
# Escalar backend a 3 réplicas
docker compose -f docker-compose.prod.yml up -d --scale backend=3 --no-recreate

# Escalar frontend a 2 réplicas
docker compose -f docker-compose.prod.yml up -d --scale frontend=2 --no-recreate

# Ver estado
docker compose -f docker-compose.prod.yml ps
```

## 🛠️ Solución de Problemas

### Backend no se conecta a Redis
```bash
# Verificar que Redis esté corriendo
docker compose -f docker-compose.prod.yml ps redis

# Ver logs de Redis
docker compose -f docker-compose.prod.yml logs redis

# Reiniciar Redis
docker compose -f docker-compose.prod.yml restart redis
```

### Socket.IO no funciona entre múltiples backends

**Causa:** Redis adapter no está configurado correctamente.

**Solución:**
```bash
# Ver logs del backend para verificar Redis adapter
docker compose -f docker-compose.prod.yml logs backend | grep -i redis

# Deberías ver: "✅ Redis adapter configurado"
```

### Nginx no balancea correctamente
```bash
# Ver configuración de Nginx
docker exec chat_nginx cat /etc/nginx/conf.d/default.conf

# Recargar configuración
docker exec chat_nginx nginx -s reload

# Ver logs de Nginx
docker compose -f docker-compose.prod.yml logs nginx
```

### El autoescalado no funciona
```bash
# Verificar que el script tiene permisos
ls -la autoscale.sh

# Ejecutar manualmente para ver errores
./autoscale.sh

# Verificar cron
crontab -l

# Ver logs del cron
tail -f /var/log/chat_autoscale.log
```

## 📈 Configuración de Autoescalado

Edita `config/autoscale.conf`:
```properties
# Backend (modo demo rápido)
MIN_BACKEND=1          # Mínimo de réplicas
MAX_BACKEND=5          # Máximo de réplicas
CPU_THRESHOLD_BACKEND=30        # Umbral de CPU bajo para escalar rápido (%)
SCALE_UP_COOLDOWN_BACKEND=20    # Espera antes de escalar hacia arriba (segundos)
SCALE_DOWN_COOLDOWN_BACKEND=40  # Espera antes de escalar hacia abajo (segundos)

# Frontend (modo demo rápido)
MIN_FRONTEND=1
MAX_FRONTEND=3
CPU_THRESHOLD_FRONTEND=30       # Umbral de CPU bajo para escalar rápido (%)
SCALE_UP_COOLDOWN_FRONTEND=20   # Espera antes de escalar hacia arriba (segundos)
SCALE_DOWN_COOLDOWN_FRONTEND=40 # Espera antes de escalar hacia abajo (segundos)
```

## 🌐 Acceso a la Aplicación

Una vez desplegado:

1. **Abrir navegador:** `http://localhost` o `http://tu-servidor-ip`
2. **Crear cuenta:** Click en "Registro"
3. **Iniciar sesión:** Usar las credenciales creadas
4. **Chatear:** ¡Disfruta del chat en tiempo real!

## 🔒 Seguridad en Producción

1. **Cambiar JWT_SECRET** en `.env` a un valor aleatorio y seguro
2. **Cambiar contraseñas de base de datos** en `.env` y `docker-compose.prod.yml`
3. **Usar HTTPS:** Configurar certificados SSL en Nginx
4. **Firewall:** Exponer solo el puerto 80/443
5. **Rate limiting:** Configurar en Nginx para prevenir ataques

## 📝 Notas Importantes

- El autoescalado requiere que Docker Compose esté disponible
- Redis es **CRÍTICO** para la sincronización entre backends
- Sin Redis, múltiples backends no compartirán mensajes correctamente
- El banner superior muestra en tiempo real qué servidor backend/frontend está activo
- Los mensajes persisten en PostgreSQL

## 🛑 Detener todo
```bash
# Detener servicios
docker compose -f docker-compose.prod.yml down

# Detener y eliminar volúmenes (¡CUIDADO! Borra la BD)
docker compose -f docker-compose.prod.yml down -v
```

## 📞 Soporte

Si encuentras problemas:
1. Revisa los logs: `docker compose -f docker-compose.prod.yml logs`
2. Verifica el estado: `docker compose -f docker-compose.prod.yml ps
3. Comprueba la conectividad de red entre servicios
---

## 🎯 **Resumen de Mejoras Realizadas**

### ✅ **Correcciones Críticas:**
1. ✅ Añadido `const os = require('os');` en `server.js`
2. ✅ Corregido `nginx/default.conf` (eliminada línea duplicada)
3. ✅ Mejorado `autoscale.sh` con logging detallado y mejor detección de réplicas
4. ✅ Añadido `nginx/nginx.conf` para configuración global
5. ✅ Mejorado manejo de reconexión en `script.js`

### 🚀 **Nuevas Funcionalidades:**
1. ✅ Banner de información que muestra servidor backend y frontend activo
2. ✅ Logging mejorado con colores y formato
3. ✅ Script de setup de cron automático
4. ✅ Verificación de health checks
5. ✅ Mejor manejo de errores y reconexión

### 📊 **Monitoreo:**
1. ✅ Visualización en tiempo real del container ID del backend
2. ✅ PID y número de conexiones activas
3. ✅ Memoria usada por el backend
4. ✅ Tiempo de actividad (uptime)
5. ✅ IP del frontend que está sirviendo

## 🏁 **Guía Rápida para Demos (desde cero):**
```bash
# 1. LIMPIAR TODO Y EMPEZAR DE CERO
docker compose -f docker-compose.prod.yml down -v
docker system prune -f   # Opcional, limpia recursos sin uso

# 2. DAR PERMISOS A TODOS LOS SCRIPTS
chmod +x *.sh

# 3. DESPLEGAR TODO (build + up)
./deploy.sh

# 4. CONFIGURAR AUTOESCALADO RÁPIDO (recomendado: cada 30 segundos)
./setup-cron.sh
# Selecciona: 1 (cada 30 segundos)

# 5. MONITOREAR EN TIEMPO REAL (en otra terminal)
./watch-scaling.sh

# 6. GENERAR CARGA (stress interactivo)
./stress-test.sh
# Ejemplo:
#   Opción de servicio: 3 (Ambos)
#   Duración: 2 (120 segundos)
#   Rondas: 3

# 7. VER LOGS DE AUTOESCALADO
tail -f /var/log/chat_autoscale.log
```

¡Tu aplicación de chat con autoescalado está lista! 🎉