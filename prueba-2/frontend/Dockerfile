# ---- Etapa 1: compilar la aplicacion React ----
FROM node:20-alpine AS build

WORKDIR /app

# Primero solo los archivos de dependencias, para aprovechar la cache de capas
COPY package.json package-lock.json ./
RUN npm ci

# Luego el codigo y el build de produccion (genera la carpeta build/)
COPY . .
RUN npm run build

# ---- Etapa 2: servir los archivos estaticos con nginx ----
FROM nginx:1.27-alpine

# Solo se copia el resultado del build: la imagen final no tiene Node ni node_modules
COPY --from=build /app/build /usr/share/nginx/html

# Plantilla procesada con envsubst al iniciar (reemplaza BACKEND_HOST/BACKEND_PORT)
COPY nginx.conf.template /etc/nginx/templates/default.conf.template

# Valores por defecto (se pueden sobrescribir en compose o Kubernetes)
ENV BACKEND_HOST=backend \
    BACKEND_PORT=8000

EXPOSE 80
