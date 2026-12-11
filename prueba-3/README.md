# Prueba 3 — CI/CD con nginx

Nginx dockerizado con su `index.html`. Cada cambio de `index.html` en `main` dispara un pipeline de GitHub Actions que construye la imagen, la publica en GHCR y actualiza el servicio en un servidor con Docker Compose.

| Archivo | Rol |
|---|---|
| `index.html` | Página servida por nginx |
| `Dockerfile` | `nginx:alpine` + `index.html` |
| `docker-compose.yml` | Servicio `web` (`8080:80`, `restart: unless-stopped`) |
| `../.github/workflows/prueba-3.yml` | Pipeline |

## 1. Pipeline

Trigger: `push` a `main` con cambios en `prueba-3/index.html` (`paths`). Cualquier otro cambio no lo ejecuta.

1. **`build-and-push`**: construye la imagen desde `prueba-3/` y la publica en `ghcr.io/<owner>/prueba-3-nginx` con dos tags: el SHA corto del commit (`abc1234`, inmutable y trazable) y `latest` (referencia móvil).
2. **`deploy`** (depende del anterior):
   - Se conecta por SSH al servidor y copia `docker-compose.yml`.
   - Ejecuta `docker compose pull && docker compose up -d` con `IMAGE_TAG=<sha>`, de modo que el servidor corre una versión exacta y no `latest`.
   - Healthcheck: consulta `http://localhost:8080` en el servidor hasta 10 veces; si no obtiene HTTP 200, el job falla.

**Comportamiento dual del deploy.** El job `deploy` decide según exista o no el secret `DEPLOY_HOST`:

- **Con `DEPLOY_HOST`:** deploy remoto por SSH, como se describió arriba.
- **Sin `DEPLOY_HOST`:** no hay servidor externo, así que el job valida el despliegue en el propio runner. Hace `docker compose pull && up -d` con la imagen recién publicada (mismo `docker-compose.yml`, mismo `IMAGE_TAG`), verifica con `curl -f http://localhost:8080` y baja el stack al terminar. Así el pipeline no falla por falta de credenciales y sigue comprobando que la imagen publicada arranca y sirve HTTP 200.

## 2. Replicar el entorno

**Local**

```bash
cd prueba-3
docker build -t prueba-3-nginx .
docker run --rm -p 8080:80 prueba-3-nginx      # http://localhost:8080
```

Para probar el compose con una imagen publicada:

```bash
IMAGE=ghcr.io/<owner>/prueba-3-nginx IMAGE_TAG=<sha> docker compose up -d
```

**GitHub Actions**

1. Repo → *Settings → Actions → General → Workflow permissions*: **Read and write permissions** (el workflow ya declara `packages: write`).
2. Servidor (VM con Docker y Compose v2, puerto 8080 abierto): crear un usuario de deploy que pertenezca al grupo `docker` y autorizar su clave pública en `~/.ssh/authorized_keys`.
3. Repo → *Settings → Secrets and variables → Actions*:

   | Secret | Contenido |
   |---|---|
   | `DEPLOY_HOST` | IP o DNS del servidor |
   | `DEPLOY_USER` | Usuario SSH |
   | `DEPLOY_SSH_KEY` | Clave privada (ed25519) correspondiente |
   | `DEPLOY_PATH` | Directorio en el servidor, p. ej. `/opt/prueba-3` |

4. Hacer push a `main` de un cambio en `prueba-3/index.html`. El servidor se autentica en GHCR con el `GITHUB_TOKEN` del run, por lo que el paquete puede ser privado.

## 3. Justificación

- **GitHub Actions:** el código ya está en GitHub, no requiere infraestructura de CI propia y `paths` resuelve el trigger en una línea.
- **GHCR:** integrado con el repositorio y autenticado con `GITHUB_TOKEN`; no hay credenciales de registry adicionales que administrar.
- **Docker Compose en un servidor:** el servicio es un único contenedor; Kubernetes o Swarm agregarían complejidad sin beneficio. El mismo `docker-compose.yml` sirve en local y en el servidor.
- **Deploy por SSH:** evita exponer una API de Docker y no requiere un runner self-hosted. Alternativa: un self-hosted runner en el servidor, que elimina SSH pero obliga a mantener el runner.
- **Tag por SHA + `latest`:** el SHA permite saber qué versión corre y volver a una anterior (`IMAGE_TAG=<sha anterior> docker compose up -d`); `latest` queda como conveniencia.
- **Healthcheck post-deploy:** un deploy sin verificación puede marcarse como exitoso con el servicio caído.

## 4. Uso de IA y criterio técnico

- **Herramientas:** Antigravity (Claude) en el editor, con acceso al repositorio y la terminal. No se utilizaron MCPs.
- **Prompts (síntesis):** solicité el Dockerfile de nginx, el compose con imagen de GHCR configurable por `IMAGE_TAG` y un workflow con trigger por `paths`, build/push con tag SHA + `latest` y deploy por SSH con healthcheck. Luego pedí que, sin servidor externo, el deploy se valide con Compose en el runner.
- **Qué delegué:** el borrador del workflow, del compose y de este README.
- **Qué revisé y decidí yo:** la plataforma (Compose + SSH frente a Kubernetes o runner self-hosted), el uso de tags inmutables, la gestión de credenciales solo vía secrets, los permisos mínimos del workflow y el comportamiento dual del deploy (SSH si hay servidor, validación en el runner si no).
- **Qué se validó:** el build de la imagen en local y la ejecución del pipeline en GitHub Actions (build, push a GHCR y validación con Compose en el runner). El deploy remoto por SSH no se probó contra un servidor real.
- **Conceptos aplicados:** CI/CD por eventos y rutas, inmutabilidad de artefactos, registry de imágenes, despliegue declarativo, verificación post-deploy y mínimo privilegio.
