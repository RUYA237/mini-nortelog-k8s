# RB-01 Despliegue desde cero

Procedimiento para levantar mini-nortelog en un equipo limpio y comprobar que funciona.

## Cuándo usarlo

- Primer despliegue tras clonar el repositorio.
- Reconstrucción completa después de `make destroy` o de un clúster roto.

## Requisitos

- Docker en marcha, k3d, kubectl, make y curl (versiones probadas en el README, sección 4).
- Puerto 8080 libre en el equipo.
- Conexión a Internet: las imágenes se descargan de Docker Hub.

## Procedimiento

1. Clonar y entrar en el repositorio.

   ```bash
   git clone https://github.com/RUYA237/mini-nortelog-k8s.git
   cd mini-nortelog-k8s
   ```

2. Crear el fichero de credenciales. Cambiar la contraseña de ejemplo si el entorno no es de laboratorio.

   ```bash
   cp .env.example .env
   ```

3. Levantar todo.

   ```bash
   make cluster secret deploy test
   ```

   Orden obligatorio: `cluster` crea el clúster, `secret` crea el Secret de PostgreSQL desde `.env` (no está en Git), `deploy` aplica los manifiestos y espera a que estén listos, `test` comprueba las URLs.

Tiempo medido en el equipo de desarrollo: 289 s (casi todo descarga de imágenes).

## Verificación

- `make test` termina sin error y muestra 200 para las tres URLs:
  - http://web.nortelog.localhost:8080
  - http://envios.nortelog.localhost:8080
  - http://adminer.nortelog.localhost:8080
- Todos los Pods en `Running` y `READY` completo:

  ```bash
  kubectl -n mini-nortelog get pods
  ```

  Esperado: 2 de `web`, 3 de `envios`, 1 de `adminer` y 1 de `postgres`.

## Problemas conocidos

| Síntoma | Causa probable | Qué hacer |
|---|---|---|
| `make cluster` falla porque el puerto 8080 está ocupado | Otro servicio usa el 8080 | Liberar el puerto o parar ese servicio y repetir |
| `make test` devuelve 000 justo tras `make start` | Traefik aún no escucha | Esperar unos segundos y repetir `make test` |
| `make images` falla con `content digest ... not found` | El almacén de imágenes containerd de Docker | El Makefile ya usa `docker save --platform`; si aparece de nuevo, comprobar la versión de Docker |
| El Pod de PostgreSQL no arranca | Falta el Secret (razonamiento: el Deployment lo lee con `envFrom`; no probado) | Ejecutar `make secret` y comprobar con `kubectl -n mini-nortelog get secret` |
| Algún Pod no llega a `Running` | Descarga lenta de imagen o error de configuración | `kubectl -n mini-nortelog describe pod <nombre>` y `kubectl -n mini-nortelog logs <nombre>` |

## Parar, reanudar y limpiar

- `make stop` y `make start`: paran y arrancan el clúster conservando los datos de PostgreSQL.
- `make destroy`: borra el clúster y también los datos. Después, repetir el procedimiento desde el paso 3.
