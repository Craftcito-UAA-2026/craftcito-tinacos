-- Seguridad de la base (Ingeniería de Datos I, punto 7). Idempotente.
-- Ejecutar como cuenta ADMINISTRATIVA con:  bash scripts/aplicar_seguridad_bd.sh
-- Variables psql:  :app_user :app_password :ana_user :ana_password :sal
--                   :worker_user :worker_password
--
-- Cuentas:
--   POSTGRES_USER (.env DB_USER) -> administración: DDL, migraciones, respaldos.
--   :app_user  -> cuenta de SERVICIO de la API: solo DML necesario, sin DDL,
--                 sin DELETE/TRUNCATE, sin acceso a otras bases.
--   :ana_user  -> ANALÍTICA de solo lectura: no ve correos ni hashes;
--                 usuarios solo a través de la vista seudonimizada.
--   :worker_user -> WORKER del outbox (PostgreSQL -> MongoDB): solo lee las columnas
--                 id, tipo, payload y enviado_en de eventos_outbox y solo puede
--                 actualizar enviado_en. Sin acceso a usuarios, pedidos ni otras tablas.

CREATE EXTENSION IF NOT EXISTS pgcrypto;

SELECT format('CREATE ROLE %I LOGIN', :'app_user')
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = :'app_user') \gexec
SELECT format('CREATE ROLE %I LOGIN', :'ana_user')
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = :'ana_user') \gexec
SELECT format('ALTER ROLE %I WITH LOGIN PASSWORD %L NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION CONNECTION LIMIT 40',
              :'app_user', :'app_password') \gexec
SELECT format('ALTER ROLE %I WITH LOGIN PASSWORD %L NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION CONNECTION LIMIT 5',
              :'ana_user', :'ana_password') \gexec
SELECT format('CREATE ROLE %I LOGIN', :'worker_user')
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = :'worker_user') \gexec
SELECT format('ALTER ROLE %I WITH LOGIN PASSWORD %L NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS NOINHERIT CONNECTION LIMIT 5',
              :'worker_user', :'worker_password') \gexec

-- Nadie crea objetos en public salvo el dueño (cierra la vía de escalada clásica).
REVOKE CREATE ON SCHEMA public FROM PUBLIC;
REVOKE ALL ON ALL TABLES IN SCHEMA public FROM PUBLIC;

-- Servicio de la API ---------------------------------------------------------
SELECT format('GRANT CONNECT ON DATABASE %I TO %I', current_database(), :'app_user') \gexec
SELECT format('GRANT USAGE ON SCHEMA public TO %I', :'app_user') \gexec
SELECT format('GRANT SELECT, INSERT, UPDATE ON ALL TABLES IN SCHEMA public TO %I', :'app_user') \gexec
SELECT format('GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO %I', :'app_user') \gexec
SELECT format('GRANT EXECUTE ON FUNCTION fn_stock_disponible(integer, integer) TO %I', :'app_user') \gexec
SELECT format('GRANT EXECUTE ON PROCEDURE sp_ajustar_inventario(integer, integer, integer) TO %I', :'app_user') \gexec
-- Métricas de monitoreo (conexiones) sin privilegios de superusuario.
SELECT format('GRANT pg_read_all_stats TO %I', :'app_user') \gexec

-- Seudonimización -------------------------------------------------------------
-- La sal vive en una tabla que solo lee el dueño; la vista se ejecuta con los
-- privilegios del dueño, así la analítica obtiene seudónimos sin ver la sal.
CREATE TABLE IF NOT EXISTS config_seudonimo (id BOOLEAN PRIMARY KEY DEFAULT TRUE CHECK (id), sal TEXT NOT NULL);
INSERT INTO config_seudonimo(sal) VALUES (:'sal') ON CONFLICT (id) DO NOTHING;
REVOKE ALL ON config_seudonimo FROM PUBLIC;

CREATE OR REPLACE VIEW v_usuarios_seudonimizados WITH (security_barrier) AS
SELECT 'U-' || substr(encode(digest(u.id::text || ':' || c.sal, 'sha256'), 'hex'), 1, 16) AS seudonimo,
       u.rol,
       date_trunc('month', u.creado_en)::date AS mes_alta,
       -- Enmascaramiento: solo primera letra y dominio (p. ej. a***@example.org).
       left(u.email, 1) || '***@' || split_part(u.email, '@', 2) AS email_enmascarado
FROM usuarios u CROSS JOIN config_seudonimo c;

CREATE OR REPLACE VIEW v_pedidos_analitica AS
SELECT p.id, p.zona, p.estado, p.total, p.creado_en,
       'U-' || substr(encode(digest(p.cliente_usuario_id::text || ':' || c.sal, 'sha256'), 'hex'), 1, 16)
         AS cliente_seudonimo
FROM pedidos p CROSS JOIN config_seudonimo c;

-- Analítica de solo lectura ---------------------------------------------------
SELECT format('GRANT CONNECT ON DATABASE %I TO %I', current_database(), :'ana_user') \gexec
SELECT format('GRANT USAGE ON SCHEMA public TO %I', :'ana_user') \gexec
SELECT format('GRANT SELECT ON productos, categorias, sucursales, inventario_sucursal, detalle_pedido, '
              'entregas, v_usuarios_seudonimizados, v_pedidos_analitica TO %I', :'ana_user') \gexec
SELECT format('REVOKE ALL ON usuarios, pedidos, config_seudonimo, eventos_outbox FROM %I', :'ana_user') \gexec
SELECT format('ALTER ROLE %I SET default_transaction_read_only = on', :'ana_user') \gexec

-- Worker del outbox (mínimo privilegio) ---------------------------------------
-- SELECT ... FOR UPDATE SKIP LOCKED necesita SELECT sobre las columnas que lee y UPDATE
-- sobre al menos una columna; UPDATE ... SET enviado_en solo necesita esa columna.
-- Se revoca todo primero para que la migración sea idempotente aunque antes hubiera más.
SELECT format('REVOKE ALL ON ALL TABLES IN SCHEMA public FROM %I', :'worker_user') \gexec
SELECT format('REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM %I', :'worker_user') \gexec
SELECT format('REVOKE ALL ON ALL FUNCTIONS IN SCHEMA public FROM %I', :'worker_user') \gexec
SELECT format('GRANT CONNECT ON DATABASE %I TO %I', current_database(), :'worker_user') \gexec
SELECT format('GRANT USAGE ON SCHEMA public TO %I', :'worker_user') \gexec
SELECT format('GRANT SELECT (id, tipo, payload, enviado_en) ON eventos_outbox TO %I', :'worker_user') \gexec
SELECT format('GRANT UPDATE (enviado_en) ON eventos_outbox TO %I', :'worker_user') \gexec
