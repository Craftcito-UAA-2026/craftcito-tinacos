-- Carga sintética del fragmento CENTRO para observar replicación con volumen real:
-- 100 000 pedidos, 100 000 detalles y sus entregas. Sin datos personales.
INSERT INTO sucursales(id, nombre, zona) VALUES (1, 'Sucursal Centro', 'centro')
ON CONFLICT (id) DO NOTHING;

INSERT INTO categorias(nombre)
SELECT unnest(ARRAY['Tinacos', 'Bombas', 'Tubería', 'Accesorios', 'Filtros'])
ON CONFLICT (nombre) DO NOTHING;

INSERT INTO productos(sku, nombre, categoria_id, precio)
SELECT format('SIN-%s', lpad(g::text, 4, '0')),
       format('Artículo sintético %s', g),
       (SELECT id FROM categorias ORDER BY id OFFSET (g % 5) LIMIT 1),
       round((150 + random() * 4500)::numeric, 2)
FROM generate_series(1, 60) AS g
ON CONFLICT (sku) DO NOTHING;

-- Existencias amplias: el trigger de descuento se ejecuta en cada detalle.
INSERT INTO inventario_sucursal(sucursal_id, producto_id, existencias)
SELECT 1, id, 100000000 FROM productos
ON CONFLICT DO NOTHING;

INSERT INTO pedidos(cliente_usuario_id, sucursal_id, zona, estado, total, creado_en)
SELECT 1 + (g % 5000), 1, 'centro',
       (ARRAY['confirmado', 'entregado', 'entregado', 'cancelado'])[1 + g % 4],
       0, timestamptz '2026-01-01' + (g % 330) * interval '1 day' + (g % 1440) * interval '1 minute'
FROM generate_series(1, 100000) AS g;

INSERT INTO detalle_pedido(pedido_id, producto_id, cantidad, precio_unitario)
SELECT p.id, pr.id, 1 + p.id % 3, pr.precio
FROM pedidos p
JOIN LATERAL (SELECT id, precio FROM productos ORDER BY id OFFSET (p.id % 60) LIMIT 1) pr ON TRUE;

UPDATE pedidos p SET total = d.subtotal
FROM (SELECT pedido_id, SUM(cantidad * precio_unitario) AS subtotal
      FROM detalle_pedido GROUP BY pedido_id) d
WHERE d.pedido_id = p.id;

INSERT INTO entregas(pedido_id, estado)
SELECT id, CASE estado WHEN 'entregado' THEN 'entregado' ELSE 'sin_asignar' END FROM pedidos;

ANALYZE;
