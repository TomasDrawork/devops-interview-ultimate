#!/bin/sh
# Entrypoint de despliegue: no ejecuta flush, makemigrations ni runserver.
set -e

if [ "$DATABASE" = "postgres" ]; then
    echo "Esperando a PostgreSQL en $SQL_HOST:$SQL_PORT..."
    while ! nc -z "$SQL_HOST" "$SQL_PORT"; do
        sleep 0.5
    done
    echo "PostgreSQL disponible"
fi

# RUN_MIGRATIONS=false delega migraciones y seed a una tarea previa al despliegue
if [ "${RUN_MIGRATIONS:-true}" = "true" ]; then
    python manage.py migrate --noinput

    if python manage.py shell -c "import sys; from django.contrib.auth import get_user_model; sys.exit(0 if get_user_model().objects.exists() else 1)"; then
        echo "Ya existen usuarios: no se carga initial_data.json"
    else
        echo "Base vacia: cargando initial_data.json"
        python manage.py loaddata initial_data.json
    fi
fi

# exec para que gunicorn reciba SIGTERM
exec "$@"
