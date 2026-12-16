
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

**Explicación.** Las peticiones entran por Traefik, que las reparte entre los Pods del Service `envios`. Si en la salida aparecen varios nombres de Pod, el reparto funciona. No tiene por qué ser exactamente igual para cada Pod, porque el reparto no es por turnos estrictos.
