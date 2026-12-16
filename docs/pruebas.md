# Pruebas

Todas las pruebas se han hecho sobre el clúster `mini-nortelog` (1 server y 2 agents) con K3s v1.35.5, en Fedora 45 y Docker.

## Prueba 1: autorreparación

**Objetivo.** Comprobar que, si borro un Pod de la web, el Deployment crea otro solo.

**Qué hago.** El Deployment `web` pide 2 réplicas. Borro uno de sus Pods con `kubectl delete pod`, compruebo con `curl` si la web responde, y miro cómo aparece el Pod nuevo y los eventos del clúster.

**Salida.**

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

**Explicación.** Un Deployment no gestiona Pods directamente, sino a través de un ReplicaSet, que vigila que el número de Pods sea el deseado (2). Al borrar uno, el ReplicaSet ve que hay 1 en vez de 2 y crea otro (`SuccessfulCreate`). El Pod nuevo se programó en el server, y como la imagen ya estaba en el nodo no hubo que descargarla. A los 2 segundos volvía a haber 2 Pods `Running`, sin que yo hiciera nada.

**Observación.** La petición que hice justo al borrar el Pod devolvió **502** en vez de 200. Lo interpreto como que Traefik aún enviaba tráfico al Pod que se estaba parando. Es una sola petición, así que no puedo medir cuánto dura ese hueco, pero indica que la recuperación es rápida y no es una caída cero. Una mejora posible sería añadir una `readinessProbe` a la web y un retardo de apagado.

**Resultado.** Implementado y comprobado. La autorreparación funciona (unos 2 s).

## Prueba 2: reparto de carga

**Objetivo.** Comprobar que varias peticiones a Envíos las atienden Pods distintos.

**Qué hago.** Hago 30 peticiones a `http://envios.nortelog.localhost:8080`. La imagen whoami responde con su `Hostname`, que es el nombre del Pod, y cuento cuántas veces responde cada uno.

**Salida.**

```
== 30 PETICIONES A ENVIOS (peticiones atendidas por cada Pod) ==
     10 Hostname: envios-6c5d845897-6rw9t
     10 Hostname: envios-6c5d845897-9rw5n
     10 Hostname: envios-6c5d845897-lvbtw
```

**Explicación.** Las peticiones entran por Traefik, que las reparte entre los Pods del Service `envios`. Salieron exactamente 10 peticiones por Pod sobre 30, lo que indica un reparto por turnos (round-robin) entre los 3 Pods.

**Resultado.** Implementado y comprobado. Los 3 Pods atienden peticiones por igual.
