# ---- Paso 1: base, variables y paquetes del sistema ----

# Python 3.10: la version mas nueva que soporta Django 4.0.1 (ver requirements.txt)
FROM python:3.10-slim

# No generar archivos .pyc y mostrar los logs en tiempo real
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

# Carpeta de trabajo dentro del contenedor
WORKDIR /app

# - gcc, libc6-dev y libpq-dev: para compilar psycopg2 (driver de PostgreSQL)
# - netcat-openbsd: entrypoint.sh usa `nc` para esperar a la base de datos
RUN apt-get update \
    && apt-get install -y --no-install-recommends gcc libc6-dev libpq-dev netcat-openbsd \
    && rm -rf /var/lib/apt/lists/*

# ---- Paso 2: dependencias de Python ----

# Se copia SOLO requirements.txt antes que el resto del codigo: mientras este
# archivo no cambie, Docker reutiliza la capa de instalacion desde la cache.
COPY requirements.txt .

# --no-cache-dir: pip no guarda archivos descargados, la imagen queda mas chica
RUN pip install --no-cache-dir -r requirements.txt

# ---- Paso 3: codigo de la aplicacion y usuario no root ----

# Ahora si se copia el resto del codigo (lo que se excluye esta en .dockerignore)
COPY . .

# Usuario sin privilegios: si alguien vulnera la app, no tiene permisos de root
RUN chmod +x entrypoint.prod.sh \
    && adduser --disabled-password --no-create-home appuser \
    && chown -R appuser:appuser /app
USER appuser

# Puerto donde escucha la API (documentacion; se publica en docker-compose)
EXPOSE 8000

# ---- Paso 4: arranque ----

# El entrypoint prepara la base (espera, migra, siembra) y despues ejecuta el CMD
ENTRYPOINT ["./entrypoint.prod.sh"]

# Servidor de produccion (reemplaza a runserver)
CMD ["gunicorn", "core.wsgi:application", "--bind", "0.0.0.0:8000", "--workers", "3"]
