"""Simulador de entregas: mapa, rutas y motor completo con un repositorio en memoria."""
import pytest

from app.simulacion import mapa
from app.simulacion.motor import Motor, destino_por_defecto


class RepoFalso:
    """Imita a PostgreSQL: guarda etapas y permite simular conflictos o caídas."""

    def __init__(self):
        self.reps = [{"id": 1, "nombre": "Bot Uno", "bot": True, "color": "#111111", "placa": "AGS-1"},
                     {"id": 2, "nombre": "Bot Dos", "bot": True, "color": "#222222", "placa": "AGS-2"},
                     {"id": 9, "nombre": "Repartidor Humano", "bot": False}]
        self.pendientes = []
        self.etapas = {}
        self.conflicto = set()
        self.falla = False
        self.creados = 0

    def repartidores(self):
        if self.falla:
            raise ConnectionError("BD caída")
        return self.reps

    def pedidos_pendientes(self):
        return self.pendientes

    def asignar(self, zona, pedido_id, usuario_id):
        if (zona, pedido_id) in self.conflicto:
            return False
        self.etapas[(zona, pedido_id)] = ["aceptado", usuario_id]
        return True

    def cambiar_etapa(self, zona, pedido_id, etapa):
        self.etapas[(zona, pedido_id)][0] = etapa

    def entregar(self, zona, pedido_id, usuario_id):
        self.etapas[(zona, pedido_id)] = ["entregado", usuario_id]

    def crear_pedido_demo(self, zona, destino):
        self.creados += 1
        pedido = {"id": 500 + self.creados, "zona": zona, "cliente_usuario_id": 77, "total": 100.0,
                  "estado_entrega": "sin_asignar", "destino_nodo": destino, "codigo_entrega": "4321"}
        self.pendientes.append(pedido)
        return pedido


def _pedido(pid, zona="centro", destino=mapa.nid(5, 5), codigo="1234"):
    return {"id": pid, "zona": zona, "cliente_usuario_id": 50, "cliente": "Ana", "total": 2899.0,
            "articulos": ["1× Tinaco 1100 L"], "estado_entrega": "sin_asignar",
            "repartidor_usuario_id": None, "destino_nodo": destino, "codigo_entrega": codigo}


def _correr(motor, segundos, paso=0.25):
    for _ in range(int(segundos / paso)):
        motor.paso(paso)


# ------------------------------------------------------------------ mapa
def test_ruta_mas_corta_y_calles_cerradas():
    ida = mapa.ruta_mas_corta(mapa.nid(0, 0), mapa.nid(6, 6))
    assert ida[0] == mapa.nid(0, 0) and ida[-1] == mapa.nid(6, 6)
    largo = sum(mapa.tramo_entre(a, b).largo for a, b in zip(ida, ida[1:]))
    assert largo == pytest.approx((910 - 90) + (650 - 70))  # Manhattan en la cuadrícula
    # Cerrar el primer tramo de la ruta obliga a otra igual de corta o más larga.
    primero = next(k for v, k in mapa.vecinos(ida[0], set()) if v == ida[1])
    otra = mapa.ruta_mas_corta(mapa.nid(0, 0), mapa.nid(6, 6), {primero})
    assert otra and otra[1] != ida[1]
    assert mapa.ruta_mas_corta(3, 3) == [3]


def test_red_conectada_y_aislamiento_detectado():
    assert mapa.conectado(set())
    esquina = mapa.nid(0, 0)
    tramos_esquina = {k for _, k in mapa.vecinos(esquina, set())}
    assert not mapa.conectado(tramos_esquina)
    assert mapa.ruta_mas_corta(esquina, mapa.nid(3, 3), tramos_esquina) is None


def test_trayecto_posicion_e_indicaciones():
    t = mapa.trayecto_desde(90, 70, mapa.nid(0, 0), mapa.nid(2, 1), set())
    assert t.total == pytest.approx(mapa.largo_ruta(mapa.nid(0, 0), mapa.nid(2, 1), set()))
    x, y, _, _ = t.posicion(t.total)
    assert (x, y) == (mapa.XS[2], mapa.YS[1])
    pasos = mapa.pasos(t)
    assert pasos[0]["giro"] == "inicio" and pasos[-1]["giro"] == "llegada"
    assert any(p["giro"] in ("derecha", "izquierda") for p in pasos)
    assert mapa.formato_distancia(10) == "120 m" and mapa.formato_distancia(100) == "1.2 km"


def test_datos_del_mapa_para_el_cliente():
    datos = mapa.datos_mapa({0})
    assert len(datos["nodos"]) == 49 and datos["tramos"][0]["cerrado"] is True
    assert {s["zona"] for s in datos["sucursales"]} == {"norte", "centro", "sur"}
    assert "Centro" in datos["colonias"][0]["etiqueta"]
    assert destino_por_defecto(7) not in mapa.NODOS_SUCURSAL


# ------------------------------------------------------------------ motor
def test_flujo_completo_bot_oferta_acepta_recoge_y_entrega():
    repo = RepoFalso()
    repo.pendientes.append(_pedido(101))
    motor = Motor(repo, semilla=1)
    motor.sincronizar()
    assert motor.pedidos[("centro", 101)].estado == "buscando"
    _correr(motor, 1)
    pedido = motor.pedidos[("centro", 101)]
    assert pedido.oferta_a in (1, 2)                       # se ofreció a un bot cercano
    _correr(motor, 6)
    assert pedido.estado in ("a_sucursal", "cargando", "en_camino")
    assert repo.etapas[("centro", 101)][0] in ("aceptado", "en_ruta")
    vista = motor.seguimiento("centro", 101, con_codigo=True)
    assert vista["repartidor"]["nombre"].startswith("Bot") and vista["codigo_entrega"] == "1234"
    assert motor.seguimiento("centro", 101, con_codigo=False).get("codigo_entrega") is None
    _correr(motor, 120)
    assert pedido.estado == "entregado"
    assert repo.etapas[("centro", 101)][0] == "entregado"
    flota = motor.flota()
    assert flota["indicadores"]["entregados"] == 1
    assert any("entregado" in linea["mensaje"] for linea in flota["bitacora"])


def test_repartidor_humano_acepta_navega_y_entrega_con_codigo():
    repo = RepoFalso()
    motor = Motor(repo, semilla=2)
    motor.sincronizar()
    motor.bots_aceptan = False                             # solo el humano puede tomarlo
    motor.conectar(9, True)
    repo.pendientes.append(_pedido(202, zona="norte"))
    motor.sincronizar()
    _correr(motor, 0.5)
    estado = motor.estado_repartidor(9)
    assert estado["oferta"] and estado["oferta"]["segundos"] <= 20 and estado["oferta"]["ganancia"] > 0
    with pytest.raises(ValueError):
        motor.conectar(9, False)                           # no se desconecta con oferta pendiente
    assert motor.responder_oferta(9, True) is True
    estado = motor.estado_repartidor(9)
    assert estado["trabajo"]["fase"] == "a_sucursal" and estado["trabajo"]["navegacion"]["texto"]
    with pytest.raises(LookupError):
        motor.confirmar_entrega(9, "0000")                 # todavía no llega
    for _ in range(4000):
        motor.paso(0.25)
        r = motor.repartidores[9]
        if r.trabajo and r.trabajo["fase"] == "en_puerta":
            break
    with pytest.raises(PermissionError):
        motor.confirmar_entrega(9, "9999")
    motor.confirmar_entrega(9, "1234")
    assert repo.etapas[("norte", 202)] == ["entregado", 9]
    assert motor.repartidores[9].entregas == 1 and motor.repartidores[9].ganancia > 0


def test_rechazo_y_tiempo_agotado_pasan_al_siguiente():
    repo = RepoFalso()
    motor = Motor(repo, semilla=3)
    motor.sincronizar()
    motor.bots_aceptan = False
    motor.conectar(9, True)
    repo.pendientes.append(_pedido(303))
    motor.sincronizar()
    _correr(motor, 0.5)
    assert motor.pedidos[("centro", 303)].oferta_a == 9
    motor.responder_oferta(9, False)
    assert 9 in motor.pedidos[("centro", 303)].rechazados
    with pytest.raises(LookupError):
        motor.responder_oferta(9, True)                    # ya no hay oferta
    _correr(motor, 3)                                      # sin candidatos: se limpia y vuelve a ofrecer
    assert motor.pedidos[("centro", 303)].oferta_a == 9
    primera = motor.repartidores[9].oferta["expira"]
    _correr(motor, 20.5)                                   # deja vencer los 20 s sin responder
    oferta = motor.repartidores[9].oferta
    assert oferta is None or oferta["expira"] > primera    # venció y, en su caso, es una oferta nueva
    assert any("tiempo agotado" in linea["mensaje"] for linea in motor.bitacora)


def test_cancelacion_y_conflicto_con_asignacion_manual():
    repo = RepoFalso()
    repo.pendientes += [_pedido(401), _pedido(402)]
    repo.conflicto.add(("centro", 402))
    motor = Motor(repo, semilla=4)
    motor.sincronizar()
    motor.cancelar("centro", 401)
    assert motor.pedidos[("centro", 401)].estado == "cancelado"
    _correr(motor, 8)
    assert motor.pedidos[("centro", 402)].estado == "externo"       # lo tomó administración
    assert motor.seguimiento("centro", 402, con_codigo=True) is None
    assert all(not r.trabajo for r in motor.repartidores.values())


def test_calle_cerrada_recalcula_y_reabre():
    repo = RepoFalso()
    repo.pendientes.append(_pedido(501, destino=mapa.nid(6, 0)))
    motor = Motor(repo, semilla=5)
    motor.sincronizar()
    _correr(motor, 6)
    nombre = motor.cerrar_calle()
    assert nombre and motor.bloqueados and mapa.conectado(motor.bloqueados)
    assert motor.flota()["cerrados"]
    motor.abrir_calles()
    assert not motor.bloqueados
    _correr(motor, 150)
    assert motor.pedidos[("centro", 501)].estado == "entregado"


def test_pedidos_automaticos_y_bd_caida():
    repo = RepoFalso()
    motor = Motor(repo, semilla=6)
    motor.sincronizar()
    motor.pedidos_automaticos = True
    motor.proximo_automatico = 0
    motor.paso(0.25)
    assert repo.creados == 1
    repo.falla = True
    motor.sincronizar()
    assert "BD caída" in motor.ultimo_error
    repo.falla = False
    motor.sincronizar()
    assert motor.ultimo_error is None
    assert any(pid == 501 for _, pid in motor.pedidos)    # el pedido generado entró al motor


def test_reanuda_pedido_en_curso_tras_reinicio():
    repo = RepoFalso()
    pedido = _pedido(601)
    pedido.update(estado_entrega="en_ruta", repartidor_usuario_id=1)
    repo.pendientes.append(pedido)
    motor = Motor(repo, semilla=7)
    motor.sincronizar()
    assert motor.pedidos[("centro", 601)].estado == "cargando"
    _correr(motor, 150)
    assert motor.pedidos[("centro", 601)].estado == "entregado"


def test_eta_y_estado_publico_del_repartidor():
    repo = RepoFalso()
    repo.pendientes.append(_pedido(701))
    motor = Motor(repo, semilla=8)
    motor.sincronizar()
    _correr(motor, 6)
    vista = motor.seguimiento("centro", 701, con_codigo=False)
    assert vista["eta_min"] is not None and vista["eta_min"] >= 0
    assert vista["destino"]["etiqueta"] == mapa.etiqueta(mapa.nid(5, 5))
    bot = motor.estado_repartidor(vista["repartidor"]["id"])
    assert bot["estado"] == "en_entrega" and bot["ruta"]
    with pytest.raises(LookupError):
        motor.estado_repartidor(12345)
