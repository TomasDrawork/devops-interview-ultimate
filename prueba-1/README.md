# Prueba 1 — Diagrama de Red (AWS)

Diagrama: ![Arquitectura AWS](arquitectura-aws.png)

Editable en [`arquitectura-aws.xml`](arquitectura-aws.xml) (importar en https://app.diagrams.net).

## Descripción de la arquitectura

Se propone una arquitectura web de tres capas en **AWS (us-east-2, Ohio)**, desplegada en una VPC con
**2 Zonas de Disponibilidad** y subredes públicas, privadas y aisladas. Es genérica y reutilizable
para distintos tipos de cliente.

**Frontend (JavaScript).** La SPA (React) se compila a archivos estáticos alojados en un bucket
**S3 privado**, servidos por **CloudFront** mediante Origin Access Control. Esto elimina servidores
que operar, escala automáticamente y reduce latencia con la red de borde. **Route 53** resuelve el
dominio y **ACM** provee los certificados TLS. **WAF** (managed rules de AWS, protección SQLi/XSS y
rate limiting) se asocia a CloudFront.

**Backend.** La API corre en **ECS Fargate** detrás de un **Application Load Balancer** en subredes
privadas de ambas AZ. Se eligió Fargate frente a EKS porque evita administrar nodos y el costo
fijo del control plane, y frente a Lambda porque ofrece un modelo de conexión estable con la base
relacional. El tráfico CloudFront → ALB usa **HTTPS** (origin `https-only`) con un header secreto
para impedir el acceso directo al ALB. Cada servicio (`api`, `worker`) tiene su propio **task role**
con mínimo privilegio.

**Red y balanceo.** El **Internet Gateway** se asocia a la VPC (componente regional, sin AZ) y es
la puerta de entrada y salida hacia internet. Un único **ALB** despliega nodos en ambas subredes
públicas (10.0.1.0/24 y 10.0.2.0/24), por lo que es Multi-AZ: recibe el tráfico desde el IGW y lo
reparte entre las tareas `api` de las dos AZ. Los NAT Gateway (uno por AZ) viven en esas mismas
subredes públicas y dan salida a internet a las tareas privadas.

**Datos.**
- *Relacional:* **Aurora PostgreSQL** con una instancia writer y una reader en AZ distintas
  (failover automático). Las tareas `api` de **ambas AZ** usan el *cluster endpoint* (writer) para
  escrituras y el *reader endpoint* para lecturas, sin importar en qué AZ corran. Así, si cae la
  AZ del writer, la capacidad de escritura se recupera tras el failover desde cualquier AZ, y no
  queda atada a las tareas de una sola zona. En el diagrama se dibuja la ruta de lectura de la AZ-B
  hacia el reader, pero el acceso es simétrico.
- *No relacional:* **DynamoDB** on-demand con PITR, accedido por VPC endpoint.
- *Caché (opcional):* **ElastiCache Redis** con cifrado en tránsito (TLS) y en reposo (KMS). En la
  estimación actual se incluye con réplica para mantener coherencia con el diagrama, aunque es un
  componente que puede prescindirse o simplificarse según la carga real.
- Las credenciales viven en **Secrets Manager** con rotación; la tarea las lee en runtime, nunca
  como variable de entorno en texto plano.

**Microservicios externos.** El backend consume 2 servicios de terceros por internet a través de
**NAT Gateway** (uno por AZ). Para operaciones **asíncronas** o tolerantes a reintentos, el flujo se
desacopla con **SQS + DLQ**: la API encola y un `worker` ejecuta con reintentos y circuit breaker,
de modo que la caída o lentitud de un tercero no degrada la API. Si algún flujo requiere respuesta
**síncrona** en tiempo real al usuario, se invocaría directamente con timeout corto, reintentos
acotados y fallback/circuit breaker en lugar de encolar.

**Observabilidad y seguridad.** CloudWatch (logs, métricas, alarmas), CloudTrail con validación de
integridad hacia un bucket S3 con **Object Lock** (modo compliance), GuardDuty para detección de
amenazas, KMS con rotación de claves y ECR para las imágenes.

## Cómo se cumple cada requisito

| Requisito | Solución |
|---|---|
| Cargas variables | CloudFront + S3 para estáticos; ECS Service Auto Scaling (CPU y requests por target); DynamoDB on-demand; SQS como buffer para flujos asíncronos; Aurora con réplica de lectura. |
| Alta disponibilidad | 2 AZ; ALB multi-AZ; tareas distribuidas; Aurora writer/reader con failover; NAT por AZ; Redis con réplica. |
| Frontend en JavaScript | SPA React en S3 + CloudFront. |
| BD relacional y no relacional | Aurora PostgreSQL y DynamoDB. |
| Consume 2 microservicios externos | Salida por NAT; desacople asíncrono con SQS/DLQ, reintentos y circuit breaker (y manejo síncrono acotado si aplica). |
| Soluciones distribuidas | CloudFront (borde), multi-AZ, SQS, DynamoDB (distribuida), Aurora storage distribuido. |

## Desafío adicional — Estimación de costo

Estimación hecha en la [Calculadora de precios de AWS](https://calculator.aws/) (región
**us-east-2 / Este de EE. UU. (Ohio)**, precios On-Demand). Archivos: [`estimacion-costos.pdf`](estimacion-costos.pdf) y
[`estimacion-costos.json`](estimacion-costos.json).

**Total: 965,67 USD/mes (≈ 11.588 USD/año).** Sin costo inicial.

### Desglose por servicio

| Servicio | USD/mes | Parámetros |
|---|---|---|
| Aurora PostgreSQL | 470,43 | 2 × `db.r6g.large` (writer + reader), 100 GB, On-Demand 100 % |
| CloudFront | 97,04 | 1 TB de salida a internet, 10 M requests HTTPS |
| NAT Gateway | 74,70 | 2 NAT (uno por AZ), 100 GB procesados cada uno |
| Fargate `api` | 72,08 | 2 tareas, 1 vCPU, 2 GB, 24/7 |
| AWS PrivateLink | 58,90 | 4 endpoints de interfaz (SQS, Secrets Manager, ECR, CloudWatch) |
| ElastiCache Redis | 46,72 | 2 nodos `cache.t4g.small` (primario + réplica) |
| Fargate `worker` | 36,04 | 2 tareas, 0,5 vCPU, 1 GB, 24/7 |
| Application Load Balancer | 20,52 | 1 ALB, ~0,7 GB/h, 10 conexiones nuevas/s, 10 req/s |
| GuardDuty | 15,40 | 100 mil eventos CloudTrail, 10 GB flow logs, 5 GB DNS |
| WAF | 15,00 | 1 ACL, 1 regla (rate limit), 3 grupos administrados, 10 M requests |
| IPv4 pública | 14,60 | 4 direcciones (2 NAT + 2 nodos del ALB) |
| DynamoDB (on-demand) | 13,13 | 20 GB, 10 M escrituras, 30 M lecturas |
| CloudWatch | 11,59 | 20 GB de logs, 5 métricas, 3 paneles |
| KMS | 6,00 | 3 CMK, 1 M requests |
| S3 auditoría | 4,80 | 100 GB, Object Lock sin costo adicional |
| SQS | 4,00 | 10 M requests estándar |
| Route 53 | 2,50 | 1 hosted zone, 5 M consultas |
| Secrets Manager | 1,20 | 3 secretos |
| S3 frontend | 0,52 | 5 GB, 1 M GET |
| ECR | 0,50 | 5 GB |
| ACM, CloudTrail, Internet Gateway | 0,00 | Certificados públicos, primer trail de gestión e IGW sin cargo |

> Nota: la calculadora exige completar la sección "NAT regional"; figura con 1 unidad y 0 GB
> sin costo. El diseño usa NAT por AZ.

### Justificación de los parámetros
- **Región us-east-2 (Ohio):** tarifa base competitiva en AWS, alineada con la estimación cargada y
  adecuada para cargas generales con alta disponibilidad Multi-AZ.
- **Aurora `db.r6g.large` x2:** instancia mínima razonable para producción con failover Multi-AZ.
  Es el 49 % del costo total y la principal palanca de optimización.
- **Fargate:** 2 tareas mínimas por servicio (una por AZ). Se asume el piso del autoscaling
  (min 2 / max 10); los picos suman costo solo mientras duran.
- **Tráfico:** 1 TB/mes y 10 M de requests como carga mediana. Al ALB solo llega la API, porque
  CloudFront sirve los estáticos desde S3.
- **NAT x2:** uno por AZ para no perder la salida a internet si cae una zona.
- **Endpoints y controles adicionales:** PrivateLink, GuardDuty, Redis y S3 Object Lock reflejan un
  perfil de seguridad y resiliencia más estricto; si se busca mayor austeridad inicial, son los
  primeros puntos a evaluar frente al ahorro de costo.

### Trade-offs

**Si el presupuesto baja un 30 %** (objetivo ≈ 676 USD, hay que recortar ≈ 290 USD):

| Acción | Ahorro aprox. | Costo / riesgo |
|---|---|---|
| Aurora de `r6g.large` a `t4g.large` | ~165 | Menos CPU sostenida; ok con tráfico moderado |
| `worker` en Fargate Spot | ~25 | Puede interrumpirse; es tolerable porque consume de SQS con reintentos |
| Savings Plan de cómputo a 1 año | ~15 | Compromiso de uso |
| Un solo NAT Gateway | ~33 | Pierde redundancia de salida a internet |
| Reducir endpoints de 4 a 2 | ~29 | Más tráfico por NAT |
| Redis sin réplica | ~23 | Menor disponibilidad de la caché |

Con estos recortes (≈ -290 USD) el total queda cerca de 675 USD. Es una estimación manual: hay
que verificarla en la calculadora. Preservaría Multi-AZ en la base y el balanceador, y sacrificaría
primero la redundancia de la caché y del NAT.

**Si el tráfico se duplica:**

| Servicio | Efecto aprox. |
|---|---|
| CloudFront | +97 USD (datos y requests) |
| Fargate | Autoscaling a ~4 tareas por servicio: +108 USD |
| NAT Gateway | +9 USD (datos procesados) |
| DynamoDB, SQS, WAF, CloudWatch | +25 USD en conjunto |
| ALB | Más LCU, unos pocos USD |

Total aproximado: +240 USD (≈ 1.200 USD/mes). Si la base se satura, se suma una réplica de lectura
(~190 USD, ≈ 1.390 USD/mes). Aurora escala mejor por lectura que por escritura, así que primero
se aprovecha el *reader endpoint* y la caché antes de subir de instancia. El costo fijo (NAT,
endpoints, Aurora) no se duplica, por eso el aumento total es menor al doble.

## Uso de IA

**Herramienta:** Antigravity (asistente de código con modelo Claude), sin MCPs.

**Prompts (síntesis, iterativos):**
1. Lectura del enunciado y propuesta de opciones de arquitectura (ECS Fargate, serverless, EKS).
2. Generación de la especificación del diagrama y de un `.drawio` base; luego ajustes a mano en
   diagrams.net (flechas, ubicación de IGW y ALB, SQS, CloudTrail).
3. Refinamiento de seguridad y resiliencia (WAF, Object Lock, cifrado de Redis, secretos, roles por
   servicio, HTTPS hacia el ALB).
4. Lista de recursos y parámetros para la calculadora, y revisión de los exports PDF/JSON.
5. Redacción del texto de arquitectura y de costos.

**Qué delegué y qué decidí yo:**
- Delegué borradores del texto, la lista de servicios y el control de errores en la calculadora.
- Decidí la arquitectura final, dibujé y corregí el diagrama y cargué la estimación.
- Revisé los resultados: se detectaron y corrigieron errores de carga (Fargate, WAF,
  endpoints y CloudWatch).

**Conceptos aplicados:** alta disponibilidad Multi-AZ, autoscaling, desacople asíncrono con colas
y DLQ, mínimo privilegio (un rol por servicio), cifrado en tránsito y en reposo, gestión de
secretos, observabilidad y auditoría, y análisis de costo frente a arquitectura.