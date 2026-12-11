#!/bin/sh
# Entrypoint de despliegue. A diferencia de entrypoint.sh (pensado para desarrollo)
# NO borra la base (flush), NO genera migraciones y NO usa runserver.
set -e

# 1) Esperar a que PostgreSQL acepte conexiones
if [ "$DATABASE" = "postgres" ]; then
    echo "Esperando a PostgreSQL en $SQL_HOST:$SQL_PORT..."
    while ! nc -z "$SQL_HOST" "$SQL_PORT"; do
        sleep 0.5
    done
    echo "PostgreSQL disponible"
fi

# 2) Aplicar las migraciones versionadas en el repositorio.
#    RUN_MIGRATIONS=false permite desactivarlo (ej. en Kubernetes, donde un Job
#    las aplica una sola vez antes de actualizar las replicas).
if [ "${RUN_MIGRATIONS:-true}" = "true" ]; then
    python manage.py migrate --noinput
fi

# 3) Cargar el usuario de prueba solo si todavia no hay usuarios (idempotente)
#    (solo cuando este contenedor es el encargado de preparar la base)
if [ "${RUN_MIGRATIONS:-true}" != "true" ]; then
    echo "RUN_MIGRATIONS=false: se omite la siembra de datos"
elif python manage.py shell -c "import sys; from django.contrib.auth import get_user_model; sys.exit(0 if get_user_model().objects.exists() else 1)"; then
    echo "Ya existen usuarios: no se carga initial_data.json"
else
    echo "Base vacia: cargando initial_data.json"
    python manage.py loaddata initial_data.json
fi

# 4) Ceder el control al comando del CMD (gunicorn). exec reemplaza el shell para
#    que el proceso reciba SIGTERM al detener el contenedor.
exec "$@"
