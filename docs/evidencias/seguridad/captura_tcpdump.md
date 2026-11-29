# Captura de tráfico con tcpdump (2026-11-29)

Comando (desde la pila de red del gateway): `tcpdump -i any -nn -A -s 0 "tcp port 443 or tcp port 8000"`
Petición: `POST https://localhost:8443/api/v1/auth/login` con credenciales ficticias (`ContrasenaDePrueba123`).

| Tramo | Paquetes | ¿Se lee la contraseña? |
|---|---:|---|
| Cliente → gateway (443, TLS) | 20 | **No**: solo bytes cifrados del handshake TLS y registros de aplicación |
| Gateway → API (8000, red Docker interna) | 13 | **Sí**: HTTP en claro |

## Fragmento cifrado (puerto 443)
```
17:04:28.368478 eth0  In  IP 172.22.0.1.38086 > 172.22.0.8.443: Flags [P.], seq 1:448, ack 1, win 126, options
E...k.@.@.t.............z.2.<%.....~Z......
4..)...e...........a.:o...5...Q.`..;.C.m......V6.YH ..+c.....R....=.x..F..K......lh..(.....,.+.0./.$.#.(.'.
.	.........=.<.5./...E........	localhost.+......................................#...
```
## Fragmento en claro (puerto 8000, red interna)
```
...r...<POST /v1/auth/login HTTP/1.0
Host: localhost
X-Real-IP: 172.22.0.1
X-Forwarded-For: 172.22.0.1
X-Forwarded-Proto: https
Connection: close
Content-Length: 71
User-Agent: curl/8.21.0
Accept: */*
Content-Type: application/json

{"email":"captura-demo@example.org","password":"ContrasenaDePrueba123"}
```

**Conclusión:** TLS protege el tramo expuesto. El tramo interno solo es aceptable porque la red `datos` es privada y no se publica; si la API y la base quedan en máquinas distintas, ese tráfico debe ir por WireGuard (`infra/seguridad/wireguard`) o TLS (`sslmode=require`).
