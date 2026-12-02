"""Ayudas comunes de las pruebas de integración."""
import uuid


def comprar(client, headers, json):
    """Flujo real de compra: cotiza y confirma el total mostrado con una clave nueva."""
    pedido = {k: v for k, v in json.items() if k != "destino_nodo"}
    q = client.post("/v1/orders/quote", headers=headers, json=pedido)
    total = q.json()["total"] if q.status_code == 200 else "0.00"
    return client.post("/v1/orders", headers=headers, json={
        **json, "total_esperado": total, "clave_idempotencia": str(uuid.uuid4())})
