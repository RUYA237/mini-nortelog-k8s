<div align="center">

# mini-nortelog-k8s

**Un clúster de Kubernetes local con k3d para una empresa ficticia: NorteLog.**

[![CI](https://github.com/RUYA237/mini-nortelog-k8s/actions/workflows/ci.yml/badge.svg)](https://github.com/RUYA237/mini-nortelog-k8s/actions/workflows/ci.yml)
![k3d](https://img.shields.io/badge/k3d-v5.9.0-0f4c81)
![K3s](https://img.shields.io/badge/K3s-v1.35.5-ffc61c)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL-16.6-336791)
![Traefik](https://img.shields.io/badge/Ingress-Traefik-24a1c1)
![License](https://img.shields.io/badge/licencia-MIT-green)

`cp .env.example .env && make cluster secret deploy test`

</div>

---

## Índice

1. [Qué es](#1-qué-es)
2. [Arquitectura](#2-arquitectura)
3. [Tecnologías](#3-tecnologías)
4. [Prerrequisitos](#4-prerrequisitos)
5. [Cómo levantarlo](#5-cómo-levantarlo)
6. [Estructura del repositorio](#6-estructura-del-repositorio)
7. [Pruebas](#7-pruebas)
8. [Limitaciones](#8-limitaciones)
9. [Lo que he aprendido y qué mejoraría](#9-lo-que-he-aprendido-y-qué-mejoraría)
10. [Autor y licencia](#10-autor-y-licencia)

---

## 1. Qué es

Un clúster de Kubernetes local, creado con k3d, que despliega los servicios de una empresa ficticia, NorteLog: una web, un servicio de envíos, una base de datos PostgreSQL y Adminer para consultarla. Todo se levanta con cuatro comandos `make` y se puede destruir y reconstruir en menos de cinco minutos.

| Servicio | Qué es | Réplicas |
|---|---|---|
| web | nginx con una página servida desde un ConfigMap | 2 |
| envios | `traefik/whoami` con probes de readiness y liveness | 3 |
| postgres | PostgreSQL con volumen persistente de 1 GiB | 1 |
| adminer | Interfaz web para consultar la base de datos | 1 |

<details>
<summary>In short (English)</summary>

A local Kubernetes cluster built with k3d for a fictional company called NorteLog.
It runs a web page, a shipping service, PostgreSQL with persistent storage and Adminer behind a single Traefik Ingress.
Anyone can clone it and run `make cluster secret deploy test`; a GitHub Actions pipeline validates and deploys it on every push.

</details>

## 2. Arquitectura

**Nivel 0: dónde vive todo.** Todo el clúster son contenedores Docker en un solo equipo.

```mermaid
flowchart LR
subgraph HOST["Equipo (Fedora + Docker)"]
direction TB
NAV["Navegador o curl"]
subgraph K3D["Contenedores de k3d"]
direction TB
LB["serverlb"]
S["server-0"]
A0["agent-0"]
A1["agent-1"]
end
end
NAV -->|"localhost:8080"| LB
LB --> S
S --- A0
S --- A1
```

**Nivel 1: cómo llega una petición.**

```mermaid
flowchart LR
U["Navegador o curl"] -->|"localhost:8080"| LB["k3d serverlb"]
LB --> T["Traefik (Ingress)"]
T -->|"web.nortelog.localhost"| W["Service web"]
T -->|"envios.nortelog.localhost"| E["Service envios"]
T -->|"adminer.nortelog.localhost"| A["Service adminer"]
```

**Nivel 2: qué hay dentro del namespace `mini-nortelog`.**

```mermaid
flowchart TB
CM["ConfigMap: empresa, autor, fecha"] --> W["web: nginx x2"]
E["envios: whoami x3 (probes readiness y liveness)"]
A["adminer x1"] -->|"Service postgres"| P["postgres x1"]
S["Secret postgres-credentials (desde .env)"] --> P
P --- V["PVC 1 GiB, StorageClass local-path"]
```

> [!NOTE]
> El clúster tiene 1 servidor y 2 agentes. Dónde cae cada Pod lo decide el planificador de Kubernetes; no lo fijo yo.

## 3. Tecnologías

| Pieza | Detalle |
|---|---|
| Clúster | k3d v5.9.0 con K3s `rancher/k3s:v1.35.5-k3s1` (fijado en `k3d/cluster.yaml`) |
| Ingress | Traefik, el que trae K3s |
| Almacenamiento | StorageClass `local-path` |
| Imágenes (nunca `latest`) | `nginx:1.27.3-alpine`, `traefik/whoami:v1.10.1`, `postgres:16.6-alpine`, `adminer:4.8.1` |
| Manifiestos | Kustomize, integrado en kubectl |
| Interfaz de uso | GNU Make |
| CI | GitHub Actions con yamllint, kubeconform y gitleaks |

## 4. Prerrequisitos

Versiones con las que lo he probado:

| Herramienta | Versión |
|---|---|
| Fedora | 45 |
| Docker | 29.10.1 |
| k3d | v5.9.0 |
| kubectl (cliente) | v1.37.4 |
| GNU Make | 4.4.1 |
| curl | 8.21.0 |

- Uso Docker, no Podman. No lo he probado con Podman, con WSL2 ni en otros sistemas.
- Con el clúster en reposo, los cuatro contenedores de k3d suman unos 1,04 GiB de RAM (medido con `docker stats`; mi equipo tiene 30 GiB).
- El puerto 8080 del equipo debe estar libre.
- El cliente kubectl va dos versiones menores por delante del servidor (v1.35.5). Solo da un aviso y todo funciona.

## 5. Cómo levantarlo

```bash
cp .env.example .env # credenciales de PostgreSQL (el .env real no se sube a Git)
make cluster secret deploy test
```

Cuando termina, `make test` comprueba que las tres URLs responden 200:

- http://web.nortelog.localhost:8080
- http://envios.nortelog.localhost:8080
- http://adminer.nortelog.localhost:8080

> [!IMPORTANT]
> El Secret no está en Git: `make secret` lo crea con `kubectl create secret` a partir de `.env`. Por eso va entre `cluster` y `deploy`.

| Objetivo | Qué hace |
|---|---|
| `make cluster` | Crea el clúster con `k3d/cluster.yaml` |
| `make secret` | Crea el namespace y el Secret de PostgreSQL desde `.env` |
| `make deploy` | Aplica `k8s/` con Kustomize y espera a que los Deployments estén listos |
| `make test` | Comprueba que las tres URLs responden 200 |
| `make images` | Precarga las imágenes en los nodos (opcional) |
| `make stop` / `make start` | Para y arranca el clúster sin perder datos |
| `make destroy` | Borra el clúster y sus datos |

En mi equipo, destruir y reconstruir todo tardó 289 s (prueba 7); casi todo es descarga de imágenes desde Docker Hub. No he medido cuánto lo reduce `make images`.

Guía paso a paso: [runbooks/RB-01-despliegue-desde-cero.md](runbooks/RB-01-despliegue-desde-cero.md).

## 6. Estructura del repositorio

```text
.
├── .github/workflows/ci.yml   # pipeline: validar y desplegar
├── .yamllint.yml              # configuración de yamllint
├── .env.example               # plantilla de credenciales (el .env real está en .gitignore)
├── Makefile
├── k3d/cluster.yaml           # definición del clúster
├── k8s/                       # manifiestos (kustomization.yaml, namespace, ingress)
│   └── web/ envios/ postgres/ adminer/
├── docs/
│   ├── adr/001-k3d.md         # por qué k3d
│   └── pruebas.md             # las 7 pruebas con salidas reales
└── runbooks/RB-01-despliegue-desde-cero.md
```

## 7. Pruebas

Las siete están en [docs/pruebas.md](docs/pruebas.md), con los comandos y las salidas reales.

| # | Prueba | Resultado resumido |
|---|---|---|
| 1 | Autorreparación | Borro un Pod y Kubernetes crea otro en unos 2 s |
| 2 | Reparto de carga | 30 peticiones a envíos: 10/10/10 entre los 3 Pods |
| 3 | Escalado | 3 → 5 → 2 réplicas; `apply` devuelve a 3 |
| 4 | Actualización y vuelta atrás | v1.10.1 → v1.10.2 y `rollout undo`, unos 30 s cada uno |
| 5 | Caída de un nodo | Nodo `NotReady` en menos de un minuto; los Pods de reemplazo aparecen a los ~5 min |
| 6 | Persistencia | Los datos sobreviven a borrar el Pod y a `stop`/`start`; se pierden con `destroy` |
| 7 | Reconstrucción total | `destroy` + `cluster secret deploy test` en 289 s |

## 8. Limitaciones

- Un solo servidor de control: no hay alta disponibilidad del plano de control.
- PostgreSQL tiene una réplica y su volumen `local-path` queda atado al nodo donde se creó (afinidad de nodo del PV). Si ese nodo cae, mi razonamiento es que la base de datos no se puede mover; no lo he probado.
- Tras la prueba 5 los Pods no se reequilibran solos cuando el nodo vuelve.
- En la prueba 5 hubo fallos esporádicos en envíos cuya causa no he determinado, y no medí cuánto duró la caída del DNS interno.
- `make test` solo comprueba el código HTTP 200, no el contenido de las páginas. La página web desplegada muestra empresa y autor, pero no la fecha que pedía el enunciado.
- El Secret se crea desde `.env`: Kubernetes lo guarda en base64, no cifrado.
- El CI despliega el clúster desde cero en GitHub Actions, pero depende de Docker Hub y de los tiempos del ejecutor: de 6 ejecuciones que llegaron a desplegar, 2 fallaron de forma intermitente (una por `make test` con código 000 y otra por Pods en `ImagePullBackOff`) y pasaron al corregir los reintentos o relanzar. No he confirmado la causa de la descarga fallida.

## 9. Lo que he aprendido y qué mejoraría

**Lo que he aprendido**

- `k3d image import` falla con el almacén de imágenes containerd de Docker; lo resuelvo con `docker save --platform` y luego importando el `.tar`.
- Kubernetes tarda unos 5 minutos en recrear los Pods de un nodo caído (tolerancia por defecto de 300 s), y los Pods viejos se quedan en `Terminating` hasta que el nodo vuelve.
- Probar el DNS interno desde un Pod depende del dominio de búsqueda del `resolv.conf`; mi primera comprobación con `nslookup` falló por eso, no porque el DNS estuviera roto.
- Un volumen `local-path` vive dentro del contenedor del nodo, así que `make destroy` borra los datos y `stop`/`start` no.
- Un Secret no debe estar en Git: lo creo en el momento del despliegue desde un `.env` ignorado.

**Qué mejoraría**

- Hacer el CI menos dependiente de Docker Hub, por ejemplo precargando las imágenes o autenticándome, para reducir los fallos intermitentes de descarga.
- Hacer que `make test` compruebe también el contenido de las páginas y no solo el código 200.
- Mostrar la fecha en la web, que es lo que pedía el enunciado.
- Probar el proyecto en WSL2 y con Podman, que aún no he comprobado.
- Sustituir el Secret en base64 por una solución con cifrado, como Sealed Secrets o un gestor externo.

## 10. Autor y licencia

Raúl Yagüe Hidalgo, 2º ASIR. Licencia MIT (ver [LICENSE](LICENSE)).

Proyecto formativo. NorteLog es una empresa ficticia y no existe ningún cliente real detrás.
