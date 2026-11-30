"""Recorrido 100 % ficticio: no lee ubicación ni datos GPS reales."""
from datetime import datetime, timezone

# Coordenadas de demostración en Aguascalientes, no domicilios de clientes reales.
PATH = [
    (21.8814, -102.3031), (21.8822, -102.3013),
    (21.8830, -102.2996), (21.8834, -102.2976),  # almacén ficticio
    (21.8845, -102.2967), (21.8860, -102.2957),
    (21.8871, -102.2939), (21.8885, -102.2926),  # cliente ficticio
]

def tracking_at(age_seconds: int) -> dict:
    """Estado determinista reproducible, con dos paradas ficticias."""
    s = max(0, age_seconds)
    if s < 8:
        stage, label, idx = "buscando", "Buscando repartidor ficticio", 0.0
    elif s < 15:
        stage, label, idx = "asignado", "SIM-001 aceptó la solicitud", 0.0
    elif s < 25:
        stage, label, idx = "al_almacen", "En camino al almacén", 1.0
    elif s < 33:
        stage, label, idx = "semaforo", "Detenido en semáforo rojo", 1.7
    elif s < 48:
        stage, label, idx = "al_almacen", "En camino al almacén", 2.0 + (s - 33) / 15
    elif s < 58:
        stage, label, idx = "recogida", "Recogiendo el tinaco", 3.0
    elif s < 80:
        stage, label, idx = "en_ruta", "En camino al cliente", 3.0 + (s - 58) / 22 * 2
    elif s < 90:
        stage, label, idx = "semaforo", "Detenido en segundo semáforo", 5.0
    elif s < 110:
        stage, label, idx = "en_ruta", "En camino al cliente", 5.0 + (s - 90) / 20 * 2
    else:
        stage, label, idx = "entregado", "Entrega simulada finalizada", 7.0
    left = min(int(idx), len(PATH) - 1)
    right = min(left + 1, len(PATH) - 1)
    fraction = idx - left
    lat = PATH[left][0] + (PATH[right][0] - PATH[left][0]) * fraction
    lon = PATH[left][1] + (PATH[right][1] - PATH[left][1]) * fraction
    return {
        "stage": stage,
        "message": label,
        "latitude": round(lat, 6),
        "longitude": round(lon, 6),
        "route": [{"lat": lat0, "lon": lon0} for lat0, lon0 in PATH],
        "pickup_index": 3,
        "progress": round(min(s, 110) / 110, 2),
        "simulation": True,
        "real_gps": False,
    }

def tracking_since(created_at: datetime, now: datetime | None = None) -> dict:
    current = now or datetime.now(timezone.utc)
    return tracking_at(int((current - created_at).total_seconds()))
