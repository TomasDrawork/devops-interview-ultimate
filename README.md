# DevOps Interview — Prueba Técnica

Entrega completa en un único repositorio. Enunciado: [Devops - Prueba Técnica.pdf](<Devops - Prueba Técnica.pdf>).

Alcance: se resuelven las consignas base de las tres pruebas y la estimación de costos de la prueba 1; no se implementó Kubernetes ni los desafíos adicionales requeridos para perfiles Semi Senior (incluido el multi-ambiente de la prueba 3).

## Índice

| Prueba | Tema | Documentación |
|---|---|---|
| 1 | Diagrama de red en AWS | [prueba-1/README.md](prueba-1/README.md) |
| 2 | Deployment Django + React.js | [prueba-2/README.md](prueba-2/README.md) |
| 3 | CI/CD con nginx | [prueba-3/README.md](prueba-3/README.md) |

## Resumen por prueba

**Prueba 1 — Diagrama de red.** Arquitectura de tres capas en AWS (**us-east-2**, Ohio) sobre una VPC con 2 AZ. Frontend React en S3 + CloudFront (con WAF, Route 53 y ACM); API y `worker` en ECS Fargate detrás de un ALB; Aurora PostgreSQL (writer + reader) como base relacional y DynamoDB como no relacional; ElastiCache Redis opcional. Los 2 microservicios externos se consumen por NAT Gateway y se desacoplan con SQS + DLQ para flujos asíncronos. Incluye diagrama (`.png` y `.xml` editable), justificación de cada requisito y estimación de costos (≈ 966 USD/mes) con trade-offs para -30 % de presupuesto y tráfico duplicado (PDF y JSON de la calculadora de AWS).

**Prueba 2 — Django + React.** Tres servicios con un único `docker-compose.yml`: PostgreSQL, backend Django con gunicorn y frontend React compilado en multi-stage y servido por Nginx, que actúa como reverse proxy de `/api/` en el mismo origen (sin CORS). Backend con usuario no root y `entrypoint.prod.sh` idempotente; un solo puerto expuesto. Instrucciones de despliegue en AWS/GCP en su README.

**Prueba 3 — CI/CD con nginx.** Imagen `nginx:alpine` con `index.html`. Workflow de GitHub Actions disparado por cambios en `prueba-3/index.html`: build, push a GHCR con tags SHA corto y `latest`, y deploy con Docker Compose por SSH, o validación en el runner si no hay servidor configurado, siempre con verificación HTTP 200.

## Uso de IA y criterio técnico

- **Herramientas:** Antigravity (Claude) como asistente en el editor, con acceso al repositorio y a la terminal. No se utilizaron MCPs.
- **Iteraciones acotadas:** trabajé prueba por prueba, con pedidos puntuales sobre archivos específicos (por ejemplo, limitando qué archivos podía leer o modificar en cada paso), y revisé cada cambio antes de avanzar.
- **Qué delegué:** borradores de Dockerfiles, compose, entrypoint, workflow y documentación.
- **Decisiones y validaciones propias:** elección de Compose frente a supervisor o Kubernetes, diseño de red y exposición de puertos, mínimo privilegio, tags inmutables, manejo de secretos fuera del repositorio, y el comportamiento del deploy sin servidor externo. Validé el build y el funcionamiento end-to-end de la prueba 2 (registro y login a través de Nginx) y la ejecución del pipeline de la prueba 3 en GitHub Actions.
- **Conceptos aplicados:** contenedores de un solo proceso, builds multi-stage, reverse proxy, idempotencia, configuración por entorno (12-factor), CI/CD por eventos y verificación post-deploy.

El detalle de prompts y revisiones de cada prueba está en la sección "Uso de IA y criterio técnico" de su README.