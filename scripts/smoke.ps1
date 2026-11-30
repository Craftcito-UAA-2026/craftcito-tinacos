# Ejecutar desde PowerShell DESPUÉS de docker compose up --build -d.
# Prueba demo local: crea usuario sintético y compra 1 unidad.
$ErrorActionPreference = 'Stop'
$base = 'http://localhost:8000'
$health = Invoke-RestMethod "$base/health"
if (-not $health.ready) { throw 'No están disponibles todos los nodos PostgreSQL' }
$products = Invoke-RestMethod "$base/v1/products?zona=centro"
Write-Host "Productos: $($products.products.Count)"
$userId = ([guid]::NewGuid().ToString('N')).Substring(0,10)
$body = @{ nombre='Cliente de Prueba'; email="demo_$userId@example.test"; password='DemoLocal2026!_Cambio' } | ConvertTo-Json
$login = Invoke-RestMethod "$base/v1/auth/register" -Method Post -Body $body -ContentType 'application/json'
$headers = @{ Authorization = "Bearer $($login.token)" }
$item = $products.products[0]
$orderJson = @{ zona='centro'; sucursal_id=1; items=@(@{producto_id=$item.id;cantidad=1}) } | ConvertTo-Json -Depth 5
$order = Invoke-RestMethod "$base/v1/orders" -Method Post -Body $orderJson -ContentType 'application/json' -Headers $headers
Write-Host "Pedido creado: $($order.id) | Total simulado: $($order.total)"
$track = Invoke-RestMethod "$base/v1/orders/centro/$($order.id)/tracking" -Headers $headers
Write-Host "Estado ficticio: $($track.stage) | Mensaje: $($track.message)"
Write-Host 'Prueba básica terminada; repetir con concurrencia controlada para verificar el último tinaco.'
