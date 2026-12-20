# Pruebas del proyecto mini-nortelog

## Objetivo

Documentar las pruebas funcionales, de disponibilidad, escalabilidad,
persistencia y recuperación del proyecto mini-nortelog desplegado en k3d.

## Entorno de pruebas

- Clúster: mini-nortelog
- Distribución: K3s mediante k3d
- Nodos: 1 servidor y 2 agentes
- Namespace: mini-nortelog
- Orquestación: Kubernetes
- Despliegue: Kustomize

## Resumen de resultados

| Nº | Prueba | Resultado | Evidencia |
|---:|---|---|---|
| 1 | Autorreparación de Web | Satisfactorio | Pods recreados y disponibles |
| 2 | Balanceo de carga de Envíos | Satisfactorio | 12 peticiones distribuidas entre 3 Pods |
| 3 | Escalado de Envíos (3 → 5 → 2 → 3) | Satisfactorio | Réplicas verificadas en cada fase |
| 4 | Rollout y rollback | Satisfactorio | Actualización y restauración de nginx:1.28.0 |
| 5 | Fallo y recuperación de agent-1 | Satisfactorio | Nodo recuperado y aplicaciones operativas |
| 6 | Persistencia de PostgreSQL | Satisfactorio | Registro conservado y PVC Bound |
| 7 | Reconstrucción completa del clúster | No ejecutada | Procedimiento documentado; sin medición |

## Prueba 1. Autorreparación de Web

**Objetivo:** comprobar que Kubernetes recrea un Pod de Web cuando se elimina.

**Procedimiento:** se eliminó el Pod `web-68645c77f6-9s7lj` mediante `kubectl delete pod`.

**Resultado esperado:** el Deployment mantiene dos réplicas disponibles y
Kubernetes crea un nuevo Pod para sustituir al eliminado.

**Resultado obtenido:** satisfactorio. Kubernetes creó automáticamente el Pod sustituto `web-68645c77f6-wn9c8`. Las dos réplicas quedaron en estado `Running` y `Ready` (1/1).

**Evidencia:** salida de `kubectl get pods -n mini-nortelog -l app=web -o wide`, donde aparecen los dos Pods activos.

## Prueba 2. Balanceo de carga de Envíos

**Objetivo:** comprobar que el Service distribuye las peticiones entre las
réplicas de Envíos.

**Procedimiento:** se enviaron 12 peticiones HTTP consecutivas al Ingress de Envíos mediante `curl`, identificando el hostname devuelto en cada respuesta.

**Resultado esperado:** las peticiones al Service pueden llegar a diferentes
réplicas del Deployment.

**Resultado obtenido:** satisfactorio. Las 12 peticiones se distribuyeron entre las tres réplicas: 4 respuestas por Pod.

**Evidencia:** salida de `curl` con los hostnames `envios-68666cc659-ffmh9`, `envios-68666cc659-xd9r5` y `envios-68666cc659-vjnz4`.

## Prueba 3. Escalado de Envíos (3 → 5 → 2 → 3)

**Objetivo:** comprobar el escalado horizontal del Deployment de Envíos.

**Procedimiento:** se modificó temporalmente el número de réplicas del Deployment mediante `kubectl scale`, siguiendo la secuencia 3 → 5 → 2 → 3.

**Resultado esperado:** el Deployment alcanza cinco réplicas y posteriormente
vuelve a dos réplicas.

**Resultado obtenido:** satisfactorio. Kubernetes alcanzó cinco réplicas, redujo el Deployment a dos y finalmente se restauraron las tres réplicas originales. Todos los Pods quedaron `Running` y `Ready` (1/1).

**Evidencia:** salidas de `kubectl get pods -n mini-nortelog -l app=envios -o wide`, con cinco, dos y finalmente tres Pods.

## Prueba 4. Rollout y rollback

**Objetivo:** comprobar que se puede actualizar la versión de una aplicación
y recuperar la revisión anterior.

**Procedimiento:** se actualizó temporalmente la imagen de Web de `nginx:1.28.0` a `nginx:1.30.9-trixie` mediante `kubectl set image`. Se comprobó el rollout, el estado de los Pods y el acceso HTTP mediante el Ingress. Después se ejecutó `kubectl rollout undo` para recuperar la revisión anterior.

**Resultado esperado:** Kubernetes aplica la actualización y permite volver
a la revisión anterior mediante rollback.

**Resultado obtenido:** satisfactorio. La actualización terminó correctamente, las dos réplicas quedaron `Running` y `Ready` (1/1), y la web respondió correctamente. El rollback restauró `nginx:1.28.0` con 2/2 réplicas disponibles.

**Evidencia:** salidas de `kubectl rollout status`, `kubectl get pods -n mini-nortelog -l app=web -o wide`, la petición `curl` al Ingress y `kubectl get deployment web -n mini-nortelog -o wide`.

## Prueba 5. Fallo y recuperación de agent-1

**Objetivo:** comprobar el comportamiento del clúster cuando uno de sus nodos
agente deja de estar disponible y verificar su recuperación.

**Procedimiento:** se detuvo el contenedor `k3d-mini-nortelog-agent-1`
mediante Docker. Se comprobó que Kubernetes detectaba el nodo como
`NotReady`. Después se inició de nuevo el contenedor y se verificó que el
nodo recuperaba el estado `Ready`. Finalmente, se revisaron los Pods, el
acceso HTTP a Web y Envíos, el estado de PostgreSQL y su PVC.

**Resultado esperado:** Kubernetes detecta la indisponibilidad del nodo y,
tras su recuperación, los servicios y recursos alojados en él vuelven a
estar operativos. Los recursos alojados en los demás nodos permanecen
disponibles.

**Resultado obtenido:** satisfactorio. Kubernetes detectó `agent-1` como
`NotReady` y, tras reiniciar el contenedor, volvió a mostrarlo como `Ready`.
Los tres Pods alojados en ese nodo (Adminer, Envíos y Web) volvieron a
estado `Running` y `Ready`, registrando un reinicio cada uno. No se observó
su reubicación a otros nodos. Web y Envíos respondieron correctamente a
través del Ingress. PostgreSQL permaneció operativo en `server-0`, sin
reinicios, y el PVC `postgres-pvc` conservó el estado `Bound`.

**Evidencia:** salidas de `docker stop`, `docker start` y `docker inspect`;
`kubectl get nodes -o wide` antes, durante y después del fallo;
`kubectl get pods -n mini-nortelog -o wide`; peticiones `curl` a los
Ingress de Web y Envíos; `kubectl get pods -n mini-nortelog -l app=postgres
-o wide` y `kubectl get pvc postgres-pvc -n mini-nortelog`.

## Prueba 6. Persistencia de PostgreSQL

**Objetivo:** comprobar que los datos almacenados en PostgreSQL permanecen
disponibles después de recrear el Pod y verificar el estado del PVC.

**Procedimiento:** se creó la tabla temporal `persistencia_test` y se
insertó un registro de prueba. Se eliminó únicamente el Pod de PostgreSQL
mediante `kubectl delete pod`, dejando que el Deployment lo recreara.
Después se consultó de nuevo el registro y se comprobó el estado del PVC.

**Resultado esperado:** el PVC permanece vinculado y los datos sobreviven
a la recreación del Pod.

**Resultado obtenido:** satisfactorio. Kubernetes creó un Pod nuevo en
estado `Running` y `Ready` (1/1). El registro de prueba permaneció intacto
tras la recreación. El PVC `postgres-pvc` conservó el estado `Bound`, con
capacidad de 1 GiB y el mismo volumen. No se ha probado todavía el reinicio
completo del clúster.

**Evidencia:** salidas de `kubectl get pods -n mini-nortelog -l app=postgres
-o wide`, `kubectl delete pod`, la consulta SQL `SELECT * FROM
persistencia_test` antes y después de recrear el Pod y
`kubectl get pvc postgres-pvc -n mini-nortelog`.

## Prueba 7. Reconstrucción completa del clúster

**Objetivo:** documentar el procedimiento previsto para reconstruir
el entorno y comprobar que el proyecto dispone de los recursos necesarios
para reproducir el despliegue.

**Procedimiento:** se revisaron el `Makefile` y la configuración
`k3d/cluster.yaml`. El procedimiento previsto consta de crear el clúster
con `make cluster`, importar las imágenes con `make images`, configurar
el Secret desde el archivo local `.env` mediante `make secret`, desplegar
los manifiestos con `make deploy` y comprobar los servicios con `make test`.

**Resultado esperado:** el clúster y sus aplicaciones pueden reconstruirse
siguiendo la configuración y los procedimientos documentados.

**Resultado obtenido:** procedimiento documentado, pero reconstrucción
completa no ejecutada. Se decidió conservar el clúster actual y el volumen
persistente de PostgreSQL para proteger los datos. Los tres nodos y las
aplicaciones permanecen operativos. Por tanto, no se ha verificado todavía
una reconstrucción real desde cero.

**Tiempo total:** no medido; la reconstrucción completa no se ha ejecutado.

**Evidencia:** revisión del `Makefile`, de `k3d/cluster.yaml` y comprobación
del estado de los nodos, Pods y PVC mediante kubectl.

## Conclusiones

Las pruebas realizadas permiten comprobar el funcionamiento general
del proyecto Mini-NorteLog sobre Kubernetes mediante un clúster k3d
de tres nodos.

Se ha verificado el despliegue y funcionamiento de las aplicaciones,
la disponibilidad de sus Pods y el acceso a los servicios mediante
Ingress. También se ha comprobado la actualización de la imagen de Web
y la posibilidad de recuperar la versión anterior mediante rollback.

La prueba de fallo de `agent-1` confirmó que Kubernetes detecta la
indisponibilidad del nodo y que, tras recuperarlo, sus aplicaciones
vuelven a estar operativas. Los servicios alojados en los demás nodos
continuaron disponibles.

En PostgreSQL se comprobó que los datos permanecen después de eliminar
y recrear su Pod. El PVC `postgres-pvc` conservó el estado `Bound`
y siguió utilizando el mismo volumen persistente.

La reconstrucción completa del clúster no se ejecutó para proteger
el almacenamiento y los datos existentes. Se documentó el procedimiento
previsto mediante el `Makefile`, pero quedan pendientes la reconstrucción
real desde cero y la medición de su duración.

En conjunto, las pruebas aportan evidencias del funcionamiento,
la recuperación de servicios y la persistencia de datos. Como mejora
futura, se recomienda realizar una reconstrucción completa en un entorno
independiente y verificar también la recuperación de una copia de
seguridad.
