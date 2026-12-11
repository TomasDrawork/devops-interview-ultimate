# Prueba 2 — Deployment Django + React.js

Aplicación dockerizada con tres servicios, levantados con un único `docker-compose.yml`:

| Servicio   | Imagen / build         | Rol                                                         |
|------------|------------------------|-------------------------------------------------------------|
| `db`       | `postgres:12-alpine`   | Base de datos (volumen `postgres_data`)                     |
| `backend`  | `./backend`            | API Django servida con gunicorn (puerto 8000, solo interno) |
| `frontend` | `./frontend`           | React compilado, servido por Nginx, que además hace proxy de `/api/` al backend |

Solo el frontend publica un puerto al host. La API y la base quedan en la red interna de Docker.

## 1. Levantar en local

Requisitos: Docker y Docker Compose v2.

```bash
cd prueba-2
cp .env.example .env        # editar POSTGRES_PASSWORD y DJANGO_SECRET_KEY
docker compose up --build
```

- Aplicación: <http://localhost:3000> (puerto configurable con `FRONTEND_PORT` en `.env`).
- La API está disponible a través del frontend, bajo `http://localhost:3000/api/`.
- Usuario inicial: el primer arranque carga el usuario `test@admin.com` desde `api/fixtures/initial_data.json` (hash en el fixture), o bien se puede registrar un usuario nuevo directamente desde **Sign UP** en `http://localhost:3000/auth/signin`.

Comandos útiles:

```bash
docker compose logs -f backend   # ver logs
docker compose down              # detener (conserva la base)
docker compose down -v           # detener y borrar la base
```

El primer arranque tarda unos minutos porque compila el frontend. El backend espera a PostgreSQL, aplica las migraciones y carga el usuario de prueba solo si la base está vacía.

## 2. Despliegue en la nube (AWS)

Opción simple y suficiente para esta app: una instancia EC2 con Docker.

1. **Red:** crear una EC2 (Ubuntu 22.04, `t3.small`) en una subred pública con un Security Group que permita 80/443 desde cualquier IP y 22 solo desde tu IP.
2. **Docker:** instalar Docker y el plugin de Compose (`curl -fsSL https://get.docker.com | sh`).
3. **Código y configuración:**
   ```bash
   git clone <url-del-repo> && cd devops-interview-ultimate/prueba-2
   cp .env.example .env     # valores reales: contraseña fuerte, SECRET_KEY aleatoria,
                            # DJANGO_ALLOWED_HOSTS=<dominio o IP>, FRONTEND_PORT=80
   docker compose up -d --build
   ```
4. **Dominio y HTTPS:** apuntar un registro DNS (Route 53) a una Elastic IP y terminar TLS con un Application Load Balancer + certificado de ACM, o con Certbot en el host.
5. **Hacia producción real:**
   - Mover la base a **RDS PostgreSQL** (Multi-AZ, backups) y quitar el servicio `db` del compose, apuntando `SQL_HOST` al endpoint de RDS.
   - Guardar los secretos en **Secrets Manager / SSM Parameter Store** en lugar de un `.env` en disco.
   - Publicar las imágenes en **ECR** y usar `image:` en vez de `build:`; para escalar, migrar a ECS Fargate con las mismas imágenes.

**Alternativa gestionada (ECS Fargate o Cloud Run + RDS/Cloud SQL):** se publican las imágenes `backend` y `frontend` en ECR/Artifact Registry y se ejecutan como servicios separados detrás de un balanceador. El frontend recibe `BACKEND_HOST`/`BACKEND_PORT` apuntando al servicio del backend (service discovery en ECS, URL del servicio en Cloud Run), y el backend recibe las variables `SQL_*` de RDS/Cloud SQL. Cuando el backend corre con varias réplicas conviene `RUN_MIGRATIONS=false` y ejecutar las migraciones como tarea única en cada release.

En GCP el esquema con VM es equivalente: Compute Engine con Docker, Cloud SQL para la base, Secret Manager y Artifact Registry.

## 3. Decisiones de diseño

**Docker Compose en lugar de supervisor o scripts.** Cada contenedor corre un único proceso. Supervisor metería Nginx, gunicorn y PostgreSQL en una sola imagen, lo que impide escalar, actualizar o reiniciar cada pieza por separado y mezcla sus logs. Un script de shell no ofrece orden de arranque, healthchecks, redes ni volúmenes. Compose declara todo eso (`depends_on` con `service_healthy`, red interna, volumen) en un solo archivo reproducible, y las imágenes son reutilizables en servicios gestionados como ECS Fargate o Cloud Run.

**Frontend multi-stage + Nginx con proxy `/api`.** La primera etapa (Node) compila React; la imagen final solo contiene Nginx y los archivos estáticos, sin Node ni `node_modules` (imagen más chica y con menos superficie de ataque). Nginx reenvía `/api/` al backend, así el navegador usa un único origen: no hace falta CORS ni exponer el backend. La plantilla de Nginx usa `BACKEND_HOST`/`BACKEND_PORT`, por lo que el mismo build sirve en Compose y en otros entornos. `try_files ... /index.html` permite que React Router resuelva rutas como `/auth/signin`.

**Usuario no root + gunicorn.** El contenedor del backend corre como `appuser`: si la aplicación es comprometida, el atacante no tiene root dentro del contenedor. `runserver` es solo para desarrollo (un proceso, sin robustez); gunicorn con 3 workers es el servidor adecuado para producción. Las dependencias se copian y se instalan antes que el código para aprovechar la caché de capas. `libc6-dev`, `gcc` y `libpq-dev` se necesitan para compilar `psycopg2`.

**`entrypoint.prod.sh` idempotente.** Se separa del `entrypoint.sh` de desarrollo, que borra la base (`flush`) en cada arranque. La versión de producción espera a PostgreSQL, aplica solo migraciones versionadas (`migrate`, que es idempotente), carga el usuario de prueba únicamente si no existen usuarios y termina con `exec "$@"` para que gunicorn reciba las señales de parada. Reiniciar o recrear el contenedor nunca destruye datos. `RUN_MIGRATIONS=false` permite delegar las migraciones a una tarea única previa al despliegue de las réplicas (por ejemplo, una task one-off en ECS o un Cloud Run Job).

**Un solo puerto expuesto.** Solo `frontend` publica puerto (`3000:80`). `db` y `backend` no son alcanzables desde fuera de la red `internal`, lo que reduce la superficie de ataque y evita exponer la API sin pasar por Nginx.

**Configuración y secretos.** Todo se parametriza por variables de entorno desde `.env`, que está en `.gitignore`; el repo solo incluye `.env.example` con valores de ejemplo.

## 4. Uso de IA y criterio técnico

- **Herramientas:** Antigravity (Claude) como asistente en el editor, con acceso al repositorio y a la terminal. No se utilizaron MCPs.
- **Prompts (síntesis):** solicité generar los Dockerfiles multi-stage, el `docker-compose.yml` con red interna y un `entrypoint.prod.sh` idempotente sin borrar datos, acotando luego la documentación al alcance del perfil y a los archivos puntuales del servicio.
- **Qué delegué:** la estructura inicial de los Dockerfiles, `docker-compose.yml`, `entrypoint.prod.sh` y el borrador de este `README.md`.
- **Qué revisé y decidí yo:** el criterio de arquitectura (Compose frente a supervisor, puerto único expuesto, usuario no root, entrypoint seguro), la compatibilidad de Python con Django 4.0.1, la inclusión de `libc6-dev` para compilar `psycopg2`, la exclusión de `.env` y credenciales reales del repositorio, la resolución de conflictos de puertos en local y la verificación end-to-end del registro y login a través de Nginx (`/api/`).
- **Conceptos aplicados:** contenedores de un solo proceso, builds multi-stage, caché de capas, mínimo privilegio, reverse proxy, idempotencia en el arranque y configuración por entorno (12-factor).
