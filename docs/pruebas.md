# Pruebas

Todas las pruebas se han hecho sobre el clúster `mini-nortelog` (1 server y 2 agents) con K3s v1.35.5, en Fedora 45 y Docker.

## Prueba 1: autorreparación

Objetivo. Comprobar que, si borro un Pod de la web, el Deployment crea otro solo.

Qué hago. El Deployment `web` pide 2 réplicas. Borro uno de sus Pods con `kubectl delete pod`, compruebo con `curl` si la web responde, y miro cómo aparece el Pod nuevo y los eventos del clúster.

Salida.

```
== ANTES (09:38:21) ==
NAME                   READY   STATUS    RESTARTS   AGE
web-854d98bdc5-922b2   1/1     Running   0          39m
web-854d98bdc5-dhq6c   1/1     Running   0          39m
== BORRO web-854d98bdc5-922b2 (09:38:21) ==
pod "web-854d98bdc5-922b2" deleted from mini-nortelog namespace
== ¿SIGUE RESPONDIENDO LA WEB? ==
web -> 502
== AL INSTANTE (09:38:22) ==
NAME                   READY   STATUS              RESTARTS   AGE
web-854d98bdc5-922b2   0/1     Completed           0          39m
web-854d98bdc5-dhq6c   1/1     Running             0          39m
web-854d98bdc5-gpscp   0/1     ContainerCreating   0          0s
deployment "web" successfully rolled out
== DESPUÉS (09:38:23) ==
NAME                   READY   STATUS    RESTARTS   AGE
web-854d98bdc5-dhq6c   1/1     Running   0          39m
web-854d98bdc5-gpscp   1/1     Running   0          2s
== EVENTOS (los relevantes) ==
3s   Normal   Killing           pod/web-854d98bdc5-922b2     Stopping container nginx
2s   Normal   Scheduled         pod/web-854d98bdc5-gpscp     Successfully assigned mini-nortelog/web-854d98bdc5-gpscp to k3d-mini-nortelog-server-0
2s   Normal   SuccessfulCreate  replicaset/web-854d98bdc5    Created pod: web-854d98bdc5-gpscp
1s   Normal   Pulled            pod/web-854d98bdc5-gpscp     Container image "nginx:1.27.3-alpine" already present on machine
1s   Normal   Created           pod/web-854d98bdc5-gpscp     Container created
1s   Normal   Started           pod/web-854d98bdc5-gpscp     Container started
```

Explicación. Un Deployment no gestiona Pods directamente, sino a través de un ReplicaSet, que vigila que el número de Pods sea el deseado (2). Al borrar uno, el ReplicaSet ve que hay 1 en vez de 2 y crea otro (`SuccessfulCreate`). El Pod nuevo se programó en el server, y como la imagen ya estaba en el nodo no hubo que descargarla. A los 2 segundos volvía a haber 2 Pods `Running`, sin que yo hiciera nada.

Observación. La petición que hice justo al borrar el Pod devolvió 502 en vez de 200. Lo interpreto como que Traefik aún enviaba tráfico al Pod que se estaba parando. Es una sola petición, así que no puedo medir cuánto dura ese hueco, pero indica que la recuperación es rápida y no es una caída cero. Una mejora posible sería añadir una `readinessProbe` a la web y un retardo de apagado.

Resultado. Implementado y comprobado. La autorreparación funciona (unos 2 s).

## Prueba 2: reparto de carga

Objetivo. Comprobar que varias peticiones a Envíos las atienden Pods distintos.

Qué hago. Hago 30 peticiones a `http://envios.nortelog.localhost:8080`. La imagen whoami responde con su `Hostname`, que es el nombre del Pod, y cuento cuántas veces responde cada uno.

Salida.

```
== 30 PETICIONES A ENVIOS (peticiones atendidas por cada Pod) ==
     10 Hostname: envios-6c5d845897-6rw9t
     10 Hostname: envios-6c5d845897-9rw5n
     10 Hostname: envios-6c5d845897-lvbtw
```

Explicación. Las peticiones entran por Traefik, que las reparte entre los Pods del Service `envios`. Salieron exactamente 10 peticiones por Pod sobre 30, lo que indica un reparto por turnos (round-robin) entre los 3 Pods.

Resultado. Implementado y comprobado. Los 3 Pods atienden peticiones por igual.

## Prueba 3: escalado

Objetivo. Comprobar que Envíos puede pasar de 3 a 5 réplicas y volver a 2.

Qué hago. Uso `kubectl scale` para pedir 5 réplicas, espero a que estén listas y miro en qué nodo se ha puesto cada una. Después pido 2 réplicas. Por último vuelvo a aplicar `kubectl apply -k k8s` para dejarlo en 3, que es lo que declara el YAML.

Salida.

```
== ANTES ==
NAME     READY   UP-TO-DATE   AVAILABLE   AGE
envios   3/3     3            3           35m
== ESCALO A 5 ==
deployment.apps/envios scaled
Waiting for deployment "envios" rollout to finish: 3 out of 5 new replicas have been updated...
Waiting for deployment "envios" rollout to finish: 3 of 5 updated replicas are available...
Waiting for deployment "envios" rollout to finish: 4 of 5 updated replicas are available...
deployment "envios" successfully rolled out
NAME                      READY   STATUS    RESTARTS   AGE   IP           NODE                         NOMINATED NODE   READINESS GATES
envios-6c5d845897-6rw9t   1/1     Running   0          35m   10.42.0.11   k3d-mini-nortelog-agent-0    <none>           <none>
envios-6c5d845897-8r7z6   1/1     Running   0          10s   10.42.0.13   k3d-mini-nortelog-agent-0    <none>           <none>
envios-6c5d845897-9mh5j   1/1     Running   0          10s   10.42.1.8    k3d-mini-nortelog-agent-1    <none>           <none>
envios-6c5d845897-9rw5n   1/1     Running   0          35m   10.42.1.7    k3d-mini-nortelog-agent-1    <none>           <none>
envios-6c5d845897-lvbtw   1/1     Running   0          35m   10.42.2.6    k3d-mini-nortelog-server-0   <none>           <none>
== ESCALO A 2 ==
deployment.apps/envios scaled
NAME                      READY   STATUS    RESTARTS   AGE
envios-6c5d845897-9rw5n   1/1     Running   0          35m
envios-6c5d845897-lvbtw   1/1     Running   0          35m
== VUELVO A LO DECLARADO (3) ==
Waiting for deployment "envios" rollout to finish: 2 of 3 updated replicas are available...
deployment "envios" successfully rolled out
NAME     READY   UP-TO-DATE   AVAILABLE   AGE
envios   3/3     3            3           35m
```

Explicación. Escalar solo cambia el número de réplicas del Deployment. El ReplicaSet crea los Pods que faltan o borra los que sobran hasta llegar a ese número. Con 5 réplicas, el planificador de Kubernetes repartió los Pods entre los tres nodos (2 en agent-0, 2 en agent-1 y 1 en server-0, columna `NODE`). Al bajar a 2, el ReplicaSet eligió él qué Pods borrar y dejó 2. Escalar con `kubectl scale` cambia el clúster pero no el fichero YAML, así que al volver a aplicar el manifiesto el Deployment vuelve a las 3 réplicas declaradas: el YAML es la fuente de verdad.

Resultado. Implementado y comprobado. El escalado a 5 tardó unos 10 s en tener todos los Pods listos.

## Prueba 4: actualización y vuelta atrás

Objetivo. Comprobar que puedo cambiar la versión de Envíos sin parar el servicio, seguir el despliegue y volver a la versión anterior.

Qué hago. Cambio la imagen del Deployment `envios` de `traefik/whoami:v1.10.1` a `v1.10.2` con `kubectl set image`, sigo el despliegue con `kubectl rollout status`, miro los ReplicaSets y el historial, y deshago el cambio con `kubectl rollout undo`.

Salida.

```
== ANTES ==
NAME     READY   UP-TO-DATE   AVAILABLE   AGE   CONTAINERS   IMAGES                   SELECTOR
envios   3/3     3            3           39m   whoami       traefik/whoami:v1.10.1   app=envios
== CAMBIO LA IMAGEN A v1.10.2 ==
deployment.apps/envios image updated
== PODS JUSTO DESPUÉS DEL CAMBIO ==
NAME                      READY   STATUS    RESTARTS   AGE
envios-6c5d845897-9rw5n   1/1     Running   0          39m
envios-6c5d845897-lvbtw   1/1     Running   0          39m
envios-6c5d845897-q6km8   1/1     Running   0          4m22s
== SIGO EL DESPLIEGUE ==
Waiting for deployment "envios" rollout to finish: 1 out of 3 new replicas have been updated...
Waiting for deployment "envios" rollout to finish: 1 out of 3 new replicas have been updated...
Waiting for deployment "envios" rollout to finish: 1 out of 3 new replicas have been updated...
Waiting for deployment "envios" rollout to finish: 2 out of 3 new replicas have been updated...
Waiting for deployment "envios" rollout to finish: 2 out of 3 new replicas have been updated...
Waiting for deployment "envios" rollout to finish: 2 out of 3 new replicas have been updated...
Waiting for deployment "envios" rollout to finish: 2 out of 3 new replicas have been updated...
Waiting for deployment "envios" rollout to finish: 1 old replicas are pending termination...
Waiting for deployment "envios" rollout to finish: 1 old replicas are pending termination...
Waiting for deployment "envios" rollout to finish: 1 old replicas are pending termination...
deployment "envios" successfully rolled out
== PODS Y REPLICASETS CON v1.10.2 ==
NAME                      READY   STATUS        RESTARTS   AGE
envios-6c5d845897-lvbtw   1/1     Terminating   0          40m
envios-fd9bf5666-kw5h2    1/1     Running       0          18s
envios-fd9bf5666-ml82v    1/1     Running       0          27s
envios-fd9bf5666-twlch    1/1     Running       0          9s
NAME                DESIRED   CURRENT   READY   AGE
envios-6c5d845897   0         0         0       40m
envios-fd9bf5666    3         3         3       29s
== HISTORIAL ==
deployment.apps/envios 
REVISION  CHANGE-CAUSE
1         <none>
2         <none>

== VUELTA ATRÁS (rollout undo) ==
Warning: resource deployments/envios was previously managed with 'kubectl apply'. Rolling back will not update the kubectl.kubernetes.io/last-applied-configuration annotation, which may cause unexpected behavior on future 'kubectl apply' operations. Consider using 'kubectl apply' with your previous configuration file instead.
deployment.apps/envios rolled back
Waiting for deployment "envios" rollout to finish: 1 out of 3 new replicas have been updated...
Waiting for deployment "envios" rollout to finish: 1 out of 3 new replicas have been updated...
Waiting for deployment "envios" rollout to finish: 1 out of 3 new replicas have been updated...
Waiting for deployment "envios" rollout to finish: 1 out of 3 new replicas have been updated...
Waiting for deployment "envios" rollout to finish: 2 out of 3 new replicas have been updated...
Waiting for deployment "envios" rollout to finish: 2 out of 3 new replicas have been updated...
Waiting for deployment "envios" rollout to finish: 2 out of 3 new replicas have been updated...
Waiting for deployment "envios" rollout to finish: 1 old replicas are pending termination...
Waiting for deployment "envios" rollout to finish: 1 old replicas are pending termination...
Waiting for deployment "envios" rollout to finish: 1 old replicas are pending termination...
deployment "envios" successfully rolled out
== DESPUÉS ==
NAME     READY   UP-TO-DATE   AVAILABLE   AGE   CONTAINERS   IMAGES                   SELECTOR
envios   3/3     3            3           40m   whoami       traefik/whoami:v1.10.1   app=envios
NAME                      READY   STATUS    RESTARTS   AGE
envios-6c5d845897-8hjc7   1/1     Running   0          9s
envios-6c5d845897-tbjcq   1/1     Running   0          22s
envios-6c5d845897-w59mb   1/1     Running   0          18s
envios-fd9bf5666-kw5h2    0/1     Error     0          41s
NAME                DESIRED   CURRENT   READY   AGE
envios-6c5d845897   3         3         3       40m
envios-fd9bf5666    0         0         0       52s
```

Explicación. Al cambiar la imagen, el Deployment crea un ReplicaSet nuevo (`fd9bf5666`) para la versión `v1.10.2` y mantiene el antiguo (`6c5d845897`) para la `v1.10.1`. La actualización es progresiva (rolling update): el ReplicaSet nuevo sube Pods de uno en uno mientras el antiguo baja los suyos, así que siempre hay Pods atendiendo. Por eso `rollout status` va informando de cuántas réplicas nuevas hay y de cuántas viejas quedan pendientes de terminar. Al acabar, el ReplicaSet antiguo queda con 0 réplicas pero no se borra, y eso es lo que permite volver atrás. El historial muestra 2 revisiones; la columna `CHANGE-CAUSE` sale vacía porque no anoté el motivo del cambio.

`rollout undo` vuelve a la revisión anterior. No crea un ReplicaSet nuevo: reactiva el antiguo `6c5d845897` (de 0 a 3 réplicas) y retira el de `v1.10.2`. `kubectl` avisa de que `undo` no actualiza la anotación `last-applied-configuration`. En este caso no molesta, porque el YAML del repositorio también declara `v1.10.1`, así que el clúster y el repositorio coinciden.

Observación. En el último listado apareció un Pod del ReplicaSet retirado en estado `Error`. Al consultarlo después ya no existía (`NotFound`), así que lo interpreto como un Pod que se estaba apagando. No he investigado por qué se mostró como `Error` en vez de `Completed`.

Resultado. Implementado y comprobado. La actualización y la vuelta atrás tardaron unos 30 s cada una y el Deployment terminó en `v1.10.1` con 3/3 réplicas.

## Prueba 5: caída de un nodo

Objetivo. Parar un nodo del clúster y observar qué servicio sigue respondiendo, qué se recupera solo y cuánto tarda.

Qué hago. Antes de parar nada miro dónde corre cada Pod. En `agent-1` están un Pod de Envíos, el único Pod de CoreDNS, metrics-server y un `svclb-traefik`. Traefik, Adminer, Postgres y la web no están en ese nodo, y el volumen de Postgres está atado a `server-0` por Node Affinity. Paro el nodo con `k3d node stop k3d-mini-nortelog-agent-1` y durante unos 9 minutos compruebo cada 10 segundos el estado del nodo, los códigos HTTP de web y Adminer, cuántas de 6 peticiones a Envíos responden, el estado de los Pods de Envíos y el de Postgres. Después arranco el nodo con `k3d node start` y miro la recuperación.

Salida con el nodo parado (cada línea es una comprobación).

```
== PARO agent-1 (09:57:07) ==
09:57:07 nodo=Ready web=200 adminer=200 envios=4/6 dns=FALLA pods_envios=[      3 Running ] postgres=Running
09:57:27 nodo=Ready web=200 adminer=200 envios=4/6 dns=FALLA pods_envios=[      3 Running ] postgres=Running
09:57:46 nodo=Ready web=200 adminer=200 envios=3/6 dns=FALLA pods_envios=[      3 Running ] postgres=Running
09:58:03 nodo=NotReady web=200 adminer=200 envios=5/6 dns=FALLA pods_envios=[      3 Running ] postgres=Running
09:58:15 nodo=NotReady web=200 adminer=200 envios=6/6 dns=FALLA pods_envios=[      3 Running ] postgres=Running
09:58:26 nodo=NotReady web=200 adminer=200 envios=5/6 dns=FALLA pods_envios=[      3 Running ] postgres=Running
09:58:38 nodo=NotReady web=200 adminer=200 envios=6/6 dns=FALLA pods_envios=[      3 Running ] postgres=Running
09:58:49 nodo=NotReady web=200 adminer=200 envios=5/6 dns=FALLA pods_envios=[      3 Running ] postgres=Running
09:59:02 nodo=NotReady web=200 adminer=200 envios=5/6 dns=FALLA pods_envios=[      3 Running ] postgres=Running
09:59:14 nodo=NotReady web=200 adminer=200 envios=6/6 dns=FALLA pods_envios=[      3 Running ] postgres=Running
09:59:25 nodo=NotReady web=200 adminer=200 envios=5/6 dns=FALLA pods_envios=[      3 Running ] postgres=Running
09:59:37 nodo=NotReady web=200 adminer=200 envios=6/6 dns=FALLA pods_envios=[      3 Running ] postgres=Running
09:59:48 nodo=NotReady web=200 adminer=200 envios=5/6 dns=FALLA pods_envios=[      3 Running ] postgres=Running
10:00:00 nodo=NotReady web=200 adminer=200 envios=6/6 dns=FALLA pods_envios=[      3 Running ] postgres=Running
10:00:11 nodo=NotReady web=200 adminer=200 envios=5/6 dns=FALLA pods_envios=[      3 Running ] postgres=Running
10:00:23 nodo=NotReady web=200 adminer=200 envios=6/6 dns=FALLA pods_envios=[      3 Running ] postgres=Running
10:00:34 nodo=NotReady web=200 adminer=200 envios=5/6 dns=FALLA pods_envios=[      3 Running ] postgres=Running
10:00:46 nodo=NotReady web=200 adminer=200 envios=6/6 dns=FALLA pods_envios=[      3 Running ] postgres=Running
10:00:56 nodo=NotReady web=200 adminer=200 envios=5/6 dns=FALLA pods_envios=[      3 Running ] postgres=Running
10:01:09 nodo=NotReady web=200 adminer=200 envios=6/6 dns=FALLA pods_envios=[      3 Running ] postgres=Running
10:01:20 nodo=NotReady web=200 adminer=200 envios=5/6 dns=FALLA pods_envios=[      3 Running ] postgres=Running
10:01:33 nodo=NotReady web=200 adminer=200 envios=5/6 dns=FALLA pods_envios=[      3 Running ] postgres=Running
10:01:45 nodo=NotReady web=200 adminer=200 envios=6/6 dns=FALLA pods_envios=[      3 Running ] postgres=Running
10:01:56 nodo=NotReady web=200 adminer=200 envios=5/6 dns=FALLA pods_envios=[      3 Running ] postgres=Running
10:02:08 nodo=NotReady web=200 adminer=200 envios=6/6 dns=FALLA pods_envios=[      3 Running ] postgres=Running
10:02:19 nodo=NotReady web=200 adminer=200 envios=5/6 dns=FALLA pods_envios=[      3 Running ] postgres=Running
10:02:31 nodo=NotReady web=200 adminer=200 envios=6/6 dns=FALLA pods_envios=[      3 Running ] postgres=Running
10:02:42 nodo=NotReady web=200 adminer=200 envios=5/6 dns=FALLA pods_envios=[      3 Running ] postgres=Running
10:02:54 nodo=NotReady web=200 adminer=200 envios=6/6 dns=FALLA pods_envios=[      3 Running       1 Terminating ] postgres=Running
10:03:05 nodo=NotReady web=200 adminer=200 envios=5/6 dns=FALLA pods_envios=[      3 Running       1 Terminating ] postgres=Running
10:03:17 nodo=NotReady web=200 adminer=200 envios=6/6 dns=FALLA pods_envios=[      3 Running       1 Terminating ] postgres=Running
10:03:28 nodo=NotReady web=200 adminer=200 envios=5/6 dns=FALLA pods_envios=[      3 Running       1 Terminating ] postgres=Running
10:03:40 nodo=NotReady web=200 adminer=200 envios=6/6 dns=FALLA pods_envios=[      3 Running       1 Terminating ] postgres=Running
10:03:51 nodo=NotReady web=200 adminer=200 envios=5/6 dns=FALLA pods_envios=[      3 Running       1 Terminating ] postgres=Running
10:04:03 nodo=NotReady web=200 adminer=200 envios=6/6 dns=FALLA pods_envios=[      3 Running       1 Terminating ] postgres=Running
10:04:14 nodo=NotReady web=200 adminer=200 envios=5/6 dns=FALLA pods_envios=[      3 Running       1 Terminating ] postgres=Running
10:04:26 nodo=NotReady web=200 adminer=200 envios=6/6 dns=FALLA pods_envios=[      3 Running       1 Terminating ] postgres=Running
10:04:37 nodo=NotReady web=200 adminer=200 envios=5/6 dns=FALLA pods_envios=[      3 Running       1 Terminating ] postgres=Running
10:04:50 nodo=NotReady web=200 adminer=200 envios=5/6 dns=FALLA pods_envios=[      3 Running       1 Terminating ] postgres=Running
10:05:02 nodo=NotReady web=200 adminer=200 envios=6/6 dns=FALLA pods_envios=[      3 Running       1 Terminating ] postgres=Running
10:05:13 nodo=NotReady web=200 adminer=200 envios=5/6 dns=FALLA pods_envios=[      3 Running       1 Terminating ] postgres=Running
10:05:26 nodo=NotReady web=200 adminer=200 envios=5/6 dns=FALLA pods_envios=[      3 Running       1 Terminating ] postgres=Running
10:05:38 nodo=NotReady web=200 adminer=200 envios=6/6 dns=FALLA pods_envios=[      3 Running       1 Terminating ] postgres=Running
10:05:49 nodo=NotReady web=200 adminer=200 envios=5/6 dns=FALLA pods_envios=[      3 Running       1 Terminating ] postgres=Running
10:06:01 nodo=NotReady web=200 adminer=200 envios=6/6 dns=FALLA pods_envios=[      3 Running       1 Terminating ] postgres=Running
```

Salida al arrancar el nodo.

```
== ARRANCO agent-1 (10:16:40) ==
[36mINFO[0m[0000] Starting node 'k3d-mini-nortelog-agent-1'    
10:16:41 nodo=NotReady envios=[      3 Running       1 Terminating ] coredns=[Terminating Running ]
10:16:46 nodo=Ready envios=[      3 Running ] coredns=[Running ]
== FINAL (10:16:47) ==
NAME                         STATUS   ROLES           AGE   VERSION
k3d-mini-nortelog-agent-0    Ready    <none>          16h   v1.35.5+k3s1
k3d-mini-nortelog-agent-1    Ready    <none>          16h   v1.35.5+k3s1
k3d-mini-nortelog-server-0   Ready    control-plane   16h   v1.35.5+k3s1
NAME                        READY   STATUS    RESTARTS   AGE   IP           NODE                         NOMINATED NODE   READINESS GATES
adminer-7875f859c4-qc29f    1/1     Running   0          53m   10.42.0.12   k3d-mini-nortelog-agent-0    <none>           <none>
envios-6c5d845897-kkrvz     1/1     Running   0          13m   10.42.0.17   k3d-mini-nortelog-agent-0    <none>           <none>
envios-6c5d845897-tbjcq     1/1     Running   0          24m   10.42.0.16   k3d-mini-nortelog-agent-0    <none>           <none>
envios-6c5d845897-w59mb     1/1     Running   0          24m   10.42.2.11   k3d-mini-nortelog-server-0   <none>           <none>
postgres-55dd47f9b5-8rqnt   1/1     Running   0          57m   10.42.2.8    k3d-mini-nortelog-server-0   <none>           <none>
web-854d98bdc5-dhq6c        1/1     Running   0          77m   10.42.0.10   k3d-mini-nortelog-agent-0    <none>           <none>
web-854d98bdc5-gpscp        1/1     Running   0          38m   10.42.2.9    k3d-mini-nortelog-server-0   <none>           <none>
NAME                                      READY   STATUS      RESTARTS      AGE   IP           NODE                         NOMINATED NODE   READINESS GATES
coredns-8db54c48d-z8xlr                   1/1     Running     0             13m   10.42.2.12   k3d-mini-nortelog-server-0   <none>           <none>
web -> 200
envios -> 200
adminer -> 200
```

Resultados observados.

- Web, Adminer y Postgres no tuvieron ninguna caída: web y Adminer devolvieron 200 en todas las comprobaciones y Postgres siguió en `Running`.
- Parada a las 09:57:07. El nodo pasó a `NotReady` entre las 09:57:46 y las 09:58:03, es decir, en menos de un minuto.
- Mientras el nodo seguía figurando como `Ready` pero estaba parado, Envíos respondió 4 de 6 y 3 de 6 peticiones. Después de `NotReady` respondió 5 o 6 de 6, con un fallo suelto aproximadamente cada 12 peticiones, que seguía apareciendo después de crearse el Pod de repuesto. No he determinado la causa. Con el nodo todavía apagado hice 30 peticiones más y respondieron las 30.
- Hacia las 10:02:54, unos 5 min 47 s después de la parada y unos 5 minutos después de `NotReady`, apareció un Pod nuevo de Envíos y otro de CoreDNS (en `server-0`). Los Pods de `agent-1` quedaron en `Terminating`.
- Al consultar los endpoints de Envíos con el nodo parado, el Pod muerto aparecía con `ready: false`, `serving: false` y `terminating: true`, y los otros tres con `ready: true`.
- Al arrancar el nodo (10:16:40) estuvo `Ready` a las 10:16:46, unos 6 s, y los Pods `Terminating` desaparecieron a la vez. `make test` dio 200 en las tres URLs. Los Pods no volvieron a `agent-1`: tras la recuperación no tiene ningún Pod del proyecto.

Explicación técnica.

Cuando paro el contenedor del nodo, el kubelet deja de enviar sus latidos al plano de control. El controlador de nodos espera un margen de gracia y, al no recibir nada, marca el nodo como `NotReady` y le añade el taint `node.kubernetes.io/unreachable`. Eso es lo que vi en menos de un minuto.

Marcar el nodo como `NotReady` no mueve los Pods. Kubernetes añade por defecto a cada Pod una tolerancia de 300 s a ese taint, y solo pasado ese tiempo los expulsa. El tiempo que medí (unos 5 minutos desde `NotReady`) coincide con ese valor. Al expulsarlos, el ReplicaSet de Envíos ve que le falta un Pod y crea uno nuevo en otro nodo, y lo mismo hace el Deployment de CoreDNS. Por eso la recuperación automática tarda unos 5 minutos y no segundos, a diferencia de la prueba 1, donde el nodo estaba sano.

El Pod antiguo queda en `Terminating` porque solo el kubelet del nodo caído puede confirmar que el contenedor se ha parado, y ese kubelet no responde. Desaparece cuando el nodo vuelve, como vi al arrancarlo.

Mientras el nodo estaba caído, el Pod muerto no recibía tráfico de forma deliberada: el EndpointSlice lo marcó como no listo, y Traefik solo envía peticiones a los endpoints listos. Por eso Envíos siguió contestando con los otros dos Pods, que estaban en `agent-0` y `server-0`.

Web, Adminer y Postgres no se vieron afectados simplemente porque no estaban en `agent-1`. En el caso de Postgres es una coincidencia relevante: con `local-path` el volumen es una carpeta dentro del contenedor del nodo donde se creó, y el PV lleva una Node Affinity hacia `server-0`. Si Postgres hubiera estado en `agent-1`, al caer el nodo no habría podido arrancar en otro sitio, porque su volumen solo existe en ese nodo, y se habría quedado sin servicio hasta recuperarlo. Esto último es un razonamiento, no lo he probado.

Punto débil detectado. CoreDNS tiene una sola réplica y estaba en `agent-1`, así que es un punto único de fallo: mientras no se reprogramó, el DNS interno (nombres de Service como `postgres` o `envios`) no tenía servidor. Mi comprobación de DNS durante la prueba usaba `nslookup`, que falla en estos Pods porque prueba el dominio de búsqueda de Tailscale heredado del equipo (`tailcb252f.ts.net`), así que no puedo decir cuánto duró el hueco real. Después de la recuperación, una resolución por nombre de Service con `wget` funcionó, con CoreDNS ya en `server-0`.

Kubernetes no reequilibra los Pods cuando el nodo vuelve: los Pods que se movieron se quedan donde están, por eso `agent-1` terminó vacío.

Mejoras propuestas (no implementadas). Subir CoreDNS a 2 réplicas, repartir las réplicas de web y Envíos entre nodos con `topologySpreadConstraints` y reducir la tolerancia de 300 s si se quiere una recuperación más rápida.

Resultado. Implementado y comprobado. Con un nodo caído, los servicios que no dependían de él siguieron sin interrupción y los que sí (un Pod de Envíos y CoreDNS) se recuperaron solos en unos 5 minutos. Quedan dos puntos abiertos que no he resuelto: la duración real de la caída del DNS y la causa de los fallos esporádicos de Envíos.

## Prueba 6: persistencia en tres niveles

Objetivo. Crear una tabla `envios` con 3 filas en PostgreSQL y comprobar si los datos sobreviven a tres situaciones: (a) borrar el Pod de PostgreSQL, (b) `make stop` y `make start`, y (c) `make destroy` seguido de la reconstrucción del clúster. Además, explicar dónde guarda realmente los datos `local-path` cuando los nodos son contenedores de Docker.

Preparación. Creo la tabla y las 3 filas con `psql` dentro del Pod de PostgreSQL y miro dónde está el volumen.

```
== CREO LA TABLA ENVIOS Y 3 FILAS ==
CREATE TABLE
INSERT 0 3
== CONTENIDO DE LA TABLA ==
 id |  origen  |  destino  |  estado   
----+----------+-----------+-----------
  1 | Bilbao   | Madrid    | en ruta
  2 | Valencia | Sevilla   | entregado
  3 | Vigo     | Barcelona | pendiente
(3 rows)

         data_directory          
---------------------------------
 /var/lib/postgresql/data/pgdata
(1 row)

```

Después busco la ruta real del volumen. Mi primer intento consultó el campo `hostPath` y salió vacío, porque el PV que crea `local-path` es de tipo `local`, así que consulté el campo correcto.

```
== CAMPOS DE RUTA DEL PV ==
27:    local:
28:      path: /var/lib/rancher/k3s/storage/pvc-1c6adecf-7d3e-4d95-b0b4-87dedf748d75_mini-nortelog_postgres-data
== RUTA: /var/lib/rancher/k3s/storage/pvc-1c6adecf-7d3e-4d95-b0b4-87dedf748d75_mini-nortelog_postgres-data ==
== CONTENIDO DENTRO DEL NODO server-0 ==
total 0
drwxrwxrwx 1 root root  12 Dec 16 08:20 .
drwx------ 1 root root 136 Dec 16 08:19 ..
drwx------ 1   70 root 512 Dec 16 08:20 pgdata
46M	/var/lib/rancher/k3s/storage/pvc-1c6adecf-7d3e-4d95-b0b4-87dedf748d75_mini-nortelog_postgres-data
== FICHEROS DE POSTGRES (primeros) ==
PG_VERSION
base
global
pg_commit_ts
pg_dynshmem
pg_hba.conf
pg_ident.conf
pg_logical
== VOLUMEN DE DOCKER QUE GUARDA /var/lib/rancher/k3s ==
volume c980cfb086f0c38f8271cc9ddca5383f923ba18f91d4ea1a8d541c03a14b77b8
== VOLÚMENES DE DOCKER AHORA ==
26
```

Dónde están realmente los datos. Al crear el PVC, el provisionador de `local-path` elige un nodo (aquí `server-0`, anotación `local.path.provisioner/selected-node`) y crea en él la carpeta `/var/lib/rancher/k3s/storage/pvc-..._mini-nortelog_postgres-data`. El PV es de tipo `local` y lleva una Node Affinity hacia ese nodo, así que cualquier Pod que use el volumen tiene que ejecutarse allí. Dentro de esa carpeta está `pgdata` con los ficheros de PostgreSQL (`PG_VERSION`, `base`, `global`...), 46 MB en total. Como los nodos de k3d son contenedores de Docker, esa carpeta no está en el disco del equipo directamente: `/var/lib/rancher/k3s` es un volumen de Docker (`c980cfb0...`) montado en el contenedor `server-0`. Es decir, los datos de la base viven en un volumen de Docker asociado al contenedor del nodo. No he consultado en qué ruta del equipo guarda Docker ese volumen.

Nivel (a): borrar el Pod de PostgreSQL.

```
== ANTES (10:21:06) ==
NAME                        READY   STATUS    RESTARTS   AGE   IP          NODE                         NOMINATED NODE   READINESS GATES
postgres-55dd47f9b5-8rqnt   1/1     Running   0          61m   10.42.2.8   k3d-mini-nortelog-server-0   <none>           <none>
 count 
-------
     3
(1 row)

== BORRO EL POD DE POSTGRES (10:21:06) ==
pod "postgres-55dd47f9b5-8rqnt" deleted from mini-nortelog namespace
Waiting for deployment "postgres" rollout to finish: 0 of 1 updated replicas are available...
deployment "postgres" successfully rolled out
== DESPUÉS (10:21:13) ==
NAME                        READY   STATUS    RESTARTS   AGE   IP           NODE                         NOMINATED NODE   READINESS GATES
postgres-55dd47f9b5-dwt4c   1/1     Running   0          7s    10.42.2.13   k3d-mini-nortelog-server-0   <none>           <none>
 id |  origen  |  destino  |  estado   
----+----------+-----------+-----------
  1 | Bilbao   | Madrid    | en ruta
  2 | Valencia | Sevilla   | entregado
  3 | Vigo     | Barcelona | pendiente
(3 rows)

== LO QUE DICE EL ARRANQUE DE POSTGRES ==
PostgreSQL Database directory appears to contain a database; Skipping initialization
2026-12-16 09:21:07.123 UTC [1] LOG:  database system is ready to accept connections
```

Explicación. El Pod es desechable, pero los datos no están en él, sino en el volumen del nodo. Al borrar el Pod, el Deployment crea otro (el nombre cambió de `8rqnt` a `dwt4c`), la Node Affinity del PV lo obliga a ejecutarse otra vez en `server-0` y monta la misma carpeta. Al arrancar, el script de la imagen de PostgreSQL detecta que ya hay una base de datos y no la inicializa (`Skipping initialization`). Las 3 filas siguen ahí y el Pod nuevo estuvo listo en 7 s.

Resultado del nivel (a). Los datos sobreviven.

Nivel (b): `make stop` y `make start`.

```
== ANTES (10:22:35) ==
volumen c980cfb086f0c38f8271cc9ddca5383f923ba18f91d4ea1a8d541c03a14b77b8
== make stop (10:22:35) ==
k3d cluster stop mini-nortelog
[36mINFO[0m[0000] Stopping cluster 'mini-nortelog'             
[36mINFO[0m[0015] Stopped cluster 'mini-nortelog'              
== make start (10:22:51) ==
k3d cluster start mini-nortelog
[36mINFO[0m[0000] Using the k3d-tools node to gather environment information 
[36mINFO[0m[0000] Starting new tools node...                   
[36mINFO[0m[0000] Starting node 'k3d-mini-nortelog-tools'      
[36mINFO[0m[0000] HostIP: using network gateway 172.19.0.1 address 
[36mINFO[0m[0000] Starting cluster 'mini-nortelog'             
[36mINFO[0m[0000] Starting servers...                          
[36mINFO[0m[0000] Starting node 'k3d-mini-nortelog-server-0'   
[36mINFO[0m[0008] Starting agents...                           
[36mINFO[0m[0008] Starting node 'k3d-mini-nortelog-agent-0'    
[36mINFO[0m[0008] Starting node 'k3d-mini-nortelog-agent-1'    
[36mINFO[0m[0014] Starting helpers...                          
[36mINFO[0m[0014] Starting node 'k3d-mini-nortelog-serverlb'   
[36mINFO[0m[0020] Injecting records for hostAliases (incl. host.k3d.internal) and for 4 network members into CoreDNS configmap... 
[36mINFO[0m[0022] Started cluster 'mini-nortelog'              
kubectl get nodes
NAME                         STATUS   ROLES           AGE   VERSION
k3d-mini-nortelog-agent-0    Ready    <none>          16h   v1.35.5+k3s1
k3d-mini-nortelog-agent-1    Ready    <none>          16h   v1.35.5+k3s1
k3d-mini-nortelog-server-0   Ready    control-plane   16h   v1.35.5+k3s1
== ESPERO A POSTGRES (10:23:14) ==
== DESPUÉS (10:23:14) ==
volumen c980cfb086f0c38f8271cc9ddca5383f923ba18f91d4ea1a8d541c03a14b77b8
NAME                        READY   STATUS    RESTARTS   AGE   IP           NODE                         NOMINATED NODE   READINESS GATES
postgres-55dd47f9b5-p8sf9   1/1     Running   0          28s   10.42.2.14   k3d-mini-nortelog-server-0   <none>           <none>
 id |  origen  |  destino  |  estado   
----+----------+-----------+-----------
  1 | Bilbao   | Madrid    | en ruta
  2 | Valencia | Sevilla   | entregado
  3 | Vigo     | Barcelona | pendiente
(3 rows)

web -> 000
make: *** [Makefile:26: test] Error 1
```

Salida de una comprobación posterior de las URLs.

```
== LA WEB RESPONDE TRAS 0 s DE ESPERA (10:27:51) ==
web -> 200
envios -> 200
adminer -> 200
```

Explicación. `k3d cluster stop` para los contenedores de los nodos pero no los elimina, y los volúmenes de Docker pertenecen a esos contenedores, así que siguen existiendo. Al arrancar, los mismos contenedores recuperan el mismo volumen: el nombre `c980cfb0...` es idéntico antes y después. La parada tardó 16 s, el arranque 23 s, y PostgreSQL ya contestaba al terminar. El Pod de PostgreSQL tiene un nombre nuevo (`p8sf9`) y 28 s de vida; no he investigado por qué se recreó en vez de reiniciarse. Con las 3 filas intactas, el único fallo fue `web -> 000` en el primer `make test`, lanzado inmediatamente después del arranque: `000` significa que `curl` no pudo conectar, y lo interpreto como que Traefik aún no estaba escuchando. La segunda comprobación (`/tmp/p6e.log`) la hice más de 4 minutos después y ya respondía todo, así que no puedo decir cuánto duró ese hueco.

Resultado del nivel (b). Los datos sobreviven.

Nivel (c): `make destroy` y reconstrucción.

Aquí añado `make secret` entre `cluster` y `deploy`. El enunciado indica `make cluster deploy`, pero el Secret no está en Git, así que hay que crearlo desde `.env` antes de desplegar. Mi razonamiento, sin haberlo probado, es que sin el Secret el Pod de PostgreSQL no podría arrancar al faltarle las credenciales y `make deploy` esperaría hasta agotar su tiempo.

```
== ANTES (10:29:06) ==
volumen de k3s: c980cfb086f0c38f8271cc9ddca5383f923ba18f91d4ea1a8d541c03a14b77b8
volúmenes de Docker: 26
== make destroy ==
k3d cluster delete mini-nortelog
[36mINFO[0m[0000] Deleting cluster 'mini-nortelog'             
[36mINFO[0m[0005] Deleting cluster network 'k3d-mini-nortelog' 
[36mINFO[0m[0005] Deleting 1 attached volumes...               
[36mINFO[0m[0005] Removing cluster details from default kubeconfig... 
[36mINFO[0m[0005] Removing standalone kubeconfig file (if there is one)... 
[36mINFO[0m[0005] Successfully deleted cluster mini-nortelog!  
== TRAS DESTROY (10:29:12, 5 s) ==
¿sigue existiendo el volumen? (1 = sí, 0 = no): 0
volúmenes de Docker: 13
== make cluster secret deploy ==
k3d cluster create --config k3d/cluster.yaml
[36mINFO[0m[0000] Using config file k3d/cluster.yaml (k3d.io/v1alpha5#simple) 
[36mINFO[0m[0000] portmapping '8080:80' targets the loadbalancer: defaulting to [servers:*:proxy agents:*:proxy] 
[36mINFO[0m[0000] Prep: Network                                
[36mINFO[0m[0000] Created network 'k3d-mini-nortelog'          
[36mINFO[0m[0000] Created image volume k3d-mini-nortelog-images 
[36mINFO[0m[0000] Starting new tools node...                   
[36mINFO[0m[0000] Starting node 'k3d-mini-nortelog-tools'      
[36mINFO[0m[0001] Creating node 'k3d-mini-nortelog-server-0'   
[36mINFO[0m[0001] Creating node 'k3d-mini-nortelog-agent-0'    
[36mINFO[0m[0001] Creating node 'k3d-mini-nortelog-agent-1'    
[36mINFO[0m[0001] Creating LoadBalancer 'k3d-mini-nortelog-serverlb' 
[36mINFO[0m[0001] Using the k3d-tools node to gather environment information 
[36mINFO[0m[0001] HostIP: using network gateway 172.19.0.1 address 
[36mINFO[0m[0001] Starting cluster 'mini-nortelog'             
[36mINFO[0m[0001] Starting servers...                          
[36mINFO[0m[0001] Starting node 'k3d-mini-nortelog-server-0'   
[36mINFO[0m[0007] Starting agents...                           
[36mINFO[0m[0007] Starting node 'k3d-mini-nortelog-agent-0'    
[36mINFO[0m[0007] Starting node 'k3d-mini-nortelog-agent-1'    
[36mINFO[0m[0010] Starting helpers...                          
[36mINFO[0m[0010] Starting node 'k3d-mini-nortelog-serverlb'   
[36mINFO[0m[0017] Injecting records for hostAliases (incl. host.k3d.internal) and for 4 network members into CoreDNS configmap... 
[36mINFO[0m[0019] Cluster 'mini-nortelog' created successfully! 
[36mINFO[0m[0019] You can now use it like this:                
kubectl cluster-info
kubectl apply -f k8s/namespace.yaml
namespace/mini-nortelog created
kubectl -n mini-nortelog create secret generic postgres-credentials --from-env-file=.env --dry-run=client -o yaml | kubectl apply -f -
secret/postgres-credentials created
kubectl -n mini-nortelog label secret postgres-credentials app=postgres part-of=mini-nortelog --overwrite
secret/postgres-credentials labeled
kubectl apply -k k8s
namespace/mini-nortelog unchanged
configmap/web-html created
service/adminer created
service/envios created
service/postgres created
service/web created
persistentvolumeclaim/postgres-data created
deployment.apps/adminer created
deployment.apps/envios created
deployment.apps/postgres created
deployment.apps/web created
ingress.networking.k8s.io/nortelog created
Waiting for deployment "web" rollout to finish: 0 out of 2 new replicas have been updated...
Waiting for deployment "web" rollout to finish: 0 of 2 updated replicas are available...
Waiting for deployment "web" rollout to finish: 1 of 2 updated replicas are available...
deployment "web" successfully rolled out
Waiting for deployment "envios" rollout to finish: 2 of 3 updated replicas are available...
deployment "envios" successfully rolled out
Waiting for deployment "postgres" rollout to finish: 0 of 1 updated replicas are available...
deployment "postgres" successfully rolled out
deployment "adminer" successfully rolled out
== COMPROBACIÓN (10:34:19, 313 s desde el inicio) ==
Did not find any relations.
ERROR:  relation "envios" does not exist
LINE 1: SELECT * FROM envios;
                      ^
command terminated with exit code 1
¿existe el volumen antiguo? (1 = sí, 0 = no): 0
volúmenes de Docker: 26
web -> 200
envios -> 200
adminer -> 200
```

Explicación. `k3d cluster delete` elimina los contenedores de los nodos y también los volúmenes asociados: el volumen `c980cfb0...` dejó de existir y el número de volúmenes de Docker bajó de 26 a 13. No he desglosado cuáles eran esos 13. Con él desapareció la carpeta `/var/lib/rancher/k3s/storage/...` y, con ella, la base de datos. Al reconstruir, k3d creó volúmenes nuevos y PostgreSQL arrancó con un directorio vacío: `\dt` no encuentra ninguna tabla y `SELECT * FROM envios` da `relation "envios" does not exist`. La reconstrucción tardó 5 min 13 s contando el `destroy` (5 s), con las tres URLs en 200 al final.

Resultado del nivel (c). Los datos se pierden.

Conclusión. Con `local-path` sobre nodos de k3d, la persistencia depende de la vida del contenedor del nodo, no del disco del equipo: el PVC sobrevive a que se borre el Pod y a parar y arrancar el clúster, pero no a borrar el clúster. En un clúster real, el volumen estaría en un disco que no depende del nodo (almacenamiento de red o del proveedor). Además, `local-path` ata el volumen a un nodo concreto, así que si ese nodo se pierde, los datos son inaccesibles hasta recuperarlo (razonamiento, no lo he probado).

Mejoras propuestas (no implementadas ni probadas). Hacer copias periódicas con `pg_dump` fuera del clúster, o montar una carpeta del equipo sobre `/var/lib/rancher/k3s/storage` con la opción de volúmenes de k3d, para que los datos sobrevivan a `make destroy`.

## Prueba 7: reconstrucción total

Objetivo. Partir de un clúster borrado y llegar a las tres URLs funcionando, midiendo cuánto tarda.

Qué hago. Ejecuto `make destroy` y después el flujo del enunciado, `make cluster secret deploy test`, midiendo con `SECONDS` el tiempo de cada fase. No uso `make images`, así que los nodos descargan las imágenes de Docker Hub. Al final listo en los eventos de Kubernetes cuánto tardó cada descarga de imagen. Inicio a las 10:37:49 y fin a las 10:42:38.

```
== INICIO (10:37:49) ==
k3d cluster delete mini-nortelog
[36mINFO[0m[0000] Deleting cluster 'mini-nortelog'             
[36mINFO[0m[0003] Deleting cluster network 'k3d-mini-nortelog' 
[36mINFO[0m[0003] Deleting 1 attached volumes...               
[36mINFO[0m[0003] Removing cluster details from default kubeconfig... 
[36mINFO[0m[0003] Removing standalone kubeconfig file (if there is one)... 
[36mINFO[0m[0003] Successfully deleted cluster mini-nortelog!  
== destroy: 3 s (acumulado 3 s) ==
k3d cluster create --config k3d/cluster.yaml
[36mINFO[0m[0000] Using config file k3d/cluster.yaml (k3d.io/v1alpha5#simple) 
[36mINFO[0m[0000] portmapping '8080:80' targets the loadbalancer: defaulting to [servers:*:proxy agents:*:proxy] 
[36mINFO[0m[0000] Prep: Network                                
[36mINFO[0m[0000] Created network 'k3d-mini-nortelog'          
[36mINFO[0m[0000] Created image volume k3d-mini-nortelog-images 
[36mINFO[0m[0000] Starting new tools node...                   
[36mINFO[0m[0000] Starting node 'k3d-mini-nortelog-tools'      
[36mINFO[0m[0001] Creating node 'k3d-mini-nortelog-server-0'   
[36mINFO[0m[0001] Creating node 'k3d-mini-nortelog-agent-0'    
[36mINFO[0m[0001] Creating node 'k3d-mini-nortelog-agent-1'    
[36mINFO[0m[0001] Creating LoadBalancer 'k3d-mini-nortelog-serverlb' 
[36mINFO[0m[0001] Using the k3d-tools node to gather environment information 
[36mINFO[0m[0001] HostIP: using network gateway 172.19.0.1 address 
[36mINFO[0m[0001] Starting cluster 'mini-nortelog'             
[36mINFO[0m[0001] Starting servers...                          
[36mINFO[0m[0001] Starting node 'k3d-mini-nortelog-server-0'   
[36mINFO[0m[0007] Starting agents...                           
[36mINFO[0m[0007] Starting node 'k3d-mini-nortelog-agent-1'    
[36mINFO[0m[0007] Starting node 'k3d-mini-nortelog-agent-0'    
[36mINFO[0m[0010] Starting helpers...                          
[36mINFO[0m[0010] Starting node 'k3d-mini-nortelog-serverlb'   
[36mINFO[0m[0016] Injecting records for hostAliases (incl. host.k3d.internal) and for 4 network members into CoreDNS configmap... 
[36mINFO[0m[0018] Cluster 'mini-nortelog' created successfully! 
[36mINFO[0m[0018] You can now use it like this:                
kubectl cluster-info
== cluster: 19 s (acumulado 22 s) ==
kubectl apply -f k8s/namespace.yaml
namespace/mini-nortelog created
kubectl -n mini-nortelog create secret generic postgres-credentials --from-env-file=.env --dry-run=client -o yaml | kubectl apply -f -
secret/postgres-credentials created
kubectl -n mini-nortelog label secret postgres-credentials app=postgres part-of=mini-nortelog --overwrite
secret/postgres-credentials labeled
== secret: 1 s (acumulado 23 s) ==
kubectl apply -k k8s
namespace/mini-nortelog unchanged
configmap/web-html created
service/adminer created
service/envios created
service/postgres created
service/web created
persistentvolumeclaim/postgres-data created
deployment.apps/adminer created
deployment.apps/envios created
deployment.apps/postgres created
deployment.apps/web created
ingress.networking.k8s.io/nortelog created
Waiting for deployment "web" rollout to finish: 0 of 2 updated replicas are available...
Waiting for deployment "web" rollout to finish: 1 of 2 updated replicas are available...
deployment "web" successfully rolled out
deployment "envios" successfully rolled out
Waiting for deployment "postgres" rollout to finish: 0 of 1 updated replicas are available...
deployment "postgres" successfully rolled out
deployment "adminer" successfully rolled out
== deploy: 265 s (acumulado 288 s) ==
web -> 200
envios -> 200
adminer -> 200
== test: 1 s (acumulado 289 s) ==
== FIN (10:42:38), TOTAL 289 s ==
== DESCARGAS DE IMÁGENES EN LOS NODOS ==
Successfully pulled image "adminer:4.8.1" in 2m26.497s
Successfully pulled image "nginx:1.27.3-alpine" in 1m28.325s
Successfully pulled image "nginx:1.27.3-alpine" in 56.538s
Successfully pulled image "postgres:16.6-alpine" in 56.626s
Successfully pulled image "rancher/klipper-helm:v0.10.0-build20260513" in 1m52.544s
Successfully pulled image "rancher/klipper-helm:v0.10.0-build20260513" in 1m52.549s
Successfully pulled image "rancher/klipper-lb:v0.4.17" in 14.867s
Successfully pulled image "rancher/klipper-lb:v0.4.17" in 19.272s
Successfully pulled image "rancher/klipper-lb:v0.4.17" in 22.801s
Successfully pulled image "rancher/local-path-provisioner:v0.0.36" in 3m7.075s
Successfully pulled image "rancher/mirrored-coredns-coredns:1.14.3" in 1m44.891s
Successfully pulled image "rancher/mirrored-library-busybox:1.37.0" in 3.891s
Successfully pulled image "rancher/mirrored-library-traefik:3.6.13" in 55.463s
Successfully pulled image "rancher/mirrored-metrics-server:v0.8.1" in 1m36.291s
Successfully pulled image "traefik/whoami:v1.10.1" in 17.747s
Successfully pulled image "traefik/whoami:v1.10.1" in 1m22.6s
Successfully pulled image "traefik/whoami:v1.10.1" in 33.59s
```

Resultados.

- destroy: 3 s.
- cluster: 19 s.
- secret: 1 s.
- deploy: 265 s.
- test: 1 s.
- Total: 289 s (4 min 49 s). Las tres URLs (web, envios y adminer) devuelven 200.

Explicación. Crear el clúster es rápido (19 s) y casi todo el tiempo está en `make deploy`, que espera a que los Pods estén listos, más del 90 % del total. Los eventos muestran que lo que lleva tiempo es la descarga de imágenes de Docker Hub, entre unos segundos y más de 3 minutos según la imagen (por ejemplo `local-path-provisioner` 3 min 7 s, `adminer` 2 min 26 s, `coredns` 1 min 44 s o `nginx` 1 min 28 s). Cada nodo es un contenedor con su propio almacén de imágenes, así que cada uno descarga por separado las que necesita (`nginx` y `whoami` aparecen varias veces). Las descargas se hacen a la vez, por eso sus tiempos no se suman. Además de las cuatro imágenes del proyecto, K3s descarga en cada clúster nuevo las suyas (CoreDNS, Traefik, metrics-server, el provisionador de `local-path`, klipper-lb y klipper-helm). Interpreto que PostgreSQL tarda en arrancar porque su PVC necesita al provisionador de `local-path`, que fue la descarga más larga, pero no lo he comprobado. En la prueba 6 la reconstrucción tardó 5 min 13 s, del mismo orden. El tiempo depende de la velocidad de conexión a Docker Hub, así que en otro equipo será distinto.

Mejora pendiente de medir. Usar `make images` entre `cluster` y `secret` para importar las cuatro imágenes del proyecto desde la caché local de Docker. No cubre las imágenes de K3s, así que habría que medir cuánto se gana.

Resultado. Implementado y comprobado. La reconstrucción total tarda unos 5 minutos en mi equipo y funciona con el flujo del enunciado.
