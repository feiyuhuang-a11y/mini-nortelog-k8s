# Mini-NorteLog Kubernetes

Proyecto formativo de despliegue y administración de una infraestructura de aplicaciones sobre Kubernetes, utilizando k3d, K3s, Docker y Kustomize.

El objetivo es desplegar varios servicios, comprobar su disponibilidad, probar la recuperación ante fallos y verificar la persistencia de PostgreSQL.

## 1. Arquitectura

El proyecto utiliza un clúster local de Kubernetes con tres nodos:

- 1 nodo servidor.
- 2 nodos agentes.
- Distribución K3s mediante k3d.
- Balanceador de carga con acceso al puerto 8082 del equipo anfitrión.
- Namespace: `mini-nortelog`.

### Componentes

| Componente | Imagen | Función |
|---|---|---|
| PostgreSQL | `postgres:16.16` | Base de datos |
| Web | `nginx:1.28.0` | Servicio web |
| Envíos | `traefik/whoami:v1.11.0` | Servicio de prueba de peticiones |
| Adminer | `adminer:6.3.2` | Administración de PostgreSQL |
| Traefik | Integrado en K3s | Controlador Ingress |

### Arquitectura del clúster

| Parámetro | Configuración |
|---|---|
| Nombre | `mini-nortelog` |
| Herramienta | k3d |
| Distribución | K3s |
| Servidores | 1 |
| Agentes | 2 |
| Imagen K3s | `rancher/k3s:v1.35.5-k3s1` |
| Puerto publicado | `8082:80` |
| Namespace | `mini-nortelog` |

## 2. Requisitos previos

Se necesitan las siguientes herramientas:

- Docker Engine.
- k3d.
- kubectl.
- GNU Make.
- curl.
- Git.

El proyecto está pensado para ejecutarse en un entorno Linux o WSL2 con Docker operativo.

## 3. Estructura del proyecto

```text
mini-nortelog-k8s/
├── .env.example
├── .github/
│   └── workflows/
│       └── validate-kubernetes.yml
├── .gitignore
├── Makefile
├── README.md
├── docs/
│   ├── adr/
│   │   └── 001-k3d.md
│   ├── estructura.txt
│   └── pruebas.md
├── k3d/
│   └── cluster.yaml
├── k8s/
│   ├── adminer/
│   ├── envios/
│   ├── postgres/
│   ├── web/
│   ├── ingress.yaml
│   ├── namespace.yaml
│   └── kustomization.yaml
└── runbooks/
```

## 4. Instalación y despliegue

Clona el repositorio:

```bash
git clone git@github.com:feiyuhuang-a11y/mini-nortelog-k8s.git
cd mini-nortelog-k8s
```

### 4.1. Configuración de PostgreSQL

Crea el archivo local de variables de entorno:

```bash
cp .env.example .env
nano .env
```

Configura una contraseña propia para PostgreSQL. El archivo `.env` contiene información sensible y no debe subirse al repositorio.

### 4.2. Creación del clúster

```bash
make cluster
```

Este comando crea el clúster k3d definido en `k3d/cluster.yaml`. Si el clúster ya existe, no es necesario volver a crearlo.

### 4.3. Preparación de imágenes

```bash
make images
```

Descarga las imágenes necesarias y las importa en los nodos del clúster.

### 4.4. Creación del secreto

```bash
make secret
```

El comando utiliza el archivo `.env` para crear o actualizar el secreto `postgres-credentials` en el namespace `mini-nortelog`.

### 4.5. Despliegue de aplicaciones

```bash
make deploy
```

Aplica los manifiestos mediante Kustomize y espera a que los despliegues estén disponibles.

### 4.6. Verificación

```bash
make test
```

Comprueba los recursos de Kubernetes y la disponibilidad de los servicios.

## 5. Acceso a los servicios

El clúster publica el puerto 80 del Ingress a través del puerto 8082 del equipo anfitrión.

| Servicio | Dirección |
|---|---|
| Web | http://web.nortelog.localhost:8082 |
| Envíos | http://envios.nortelog.localhost:8082 |
| Adminer | http://adminer.nortelog.localhost:8082 |

Si los nombres `.localhost` no se resuelven en el navegador, será necesario configurar su resolución local.

Para administrar PostgreSQL desde Adminer:

- Sistema: PostgreSQL.
- Servidor: `postgres`.
- Puerto: `5432`.
- Base de datos y usuario: los definidos en `.env`.
- Contraseña: la definida en `.env`.

## 6. Persistencia de PostgreSQL

PostgreSQL utiliza un PersistentVolumeClaim llamado `postgres-pvc`, con las siguientes características:

- Capacidad solicitada: 1 GiB.
- Modo de acceso: `ReadWriteOnce`.
- StorageClass: `local-path`.
- Punto de montaje: `/var/lib/postgresql/data`.

La persistencia se comprobó eliminando el Pod de PostgreSQL y verificando que los datos seguían disponibles después de su recreación.

El volumen utiliza almacenamiento local del clúster. Por tanto, eliminar el clúster puede provocar la pérdida de los datos. No debe confundirse la persistencia ante la recreación de un Pod con una copia de seguridad.

## 7. Pruebas y documentación

Los procedimientos y resultados de las pruebas se encuentran en `docs/pruebas.md`.

Se han documentado comprobaciones de:

- Recuperación automática de Pods.
- Distribución de peticiones entre réplicas.
- Escalado de la aplicación.
- Actualización y rollback de imágenes.
- Recuperación ante la caída de un nodo agente.
- Persistencia de PostgreSQL mediante PVC.

La reconstrucción completa del clúster está documentada, pero no se ha ejecutado como prueba para proteger los datos existentes.

La decisión de utilizar k3d está documentada en `docs/adr/001-k3d.md`.

## 8. Integración continua

El repositorio incorpora GitHub Actions mediante:

`.github/workflows/validate-kubernetes.yml`

El workflow valida los manifiestos de Kubernetes utilizando Kustomize y kubectl, y comprueba que no se utilicen referencias explícitas a la etiqueta `latest`.

Esta integración continua valida la configuración; no realiza un despliegue automático en producción.

## 9. Comandos habituales

| Comando | Función |
|---|---|
| `make cluster` | Crear el clúster k3d |
| `make images` | Descargar e importar imágenes |
| `make secret` | Crear o actualizar el secreto |
| `make deploy` | Desplegar los recursos |
| `make test` | Comprobar el despliegue |
| `make stop` | Detener los nodos |
| `make start` | Iniciar los nodos |

**Importante:** el objetivo `make destroy` elimina el clúster. Debido al almacenamiento local de PostgreSQL, puede ocasionar pérdida de datos. No debe utilizarse sin disponer antes de una copia de seguridad verificada.

## 10. Alcance del proyecto

Mini-NorteLog es un proyecto formativo para practicar administración de Kubernetes, despliegue de aplicaciones, almacenamiento persistente, escalado, recuperación ante fallos y validación automatizada.

La infraestructura k3d es local y no representa una configuración de alta disponibilidad de producción.
