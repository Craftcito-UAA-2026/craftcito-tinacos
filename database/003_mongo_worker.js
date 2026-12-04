// Cuenta de servicio del worker del outbox en MongoDB (mínimo privilegio). Idempotente.
// La ejecuta scripts/aplicar_seguridad_bd.sh con la cuenta root, que antepone:
//   const B64_USUARIO = "...", B64_CLAVE = "...", B64_BASE = "...";
// (valores en base64 para que ninguna comilla de la contraseña rompa el script y para
// que la contraseña no aparezca en la línea de comandos).
//
// El rol solo permite lo que hace scripts/dispatch_outbox.py sobre <base>.eventos:
//   - insert/update: bulk_write con UpdateOne(..., upsert=True) y $setOnInsert;
//   - createIndex/createCollection: índices event_id (único) y (zone, created_at).
// No puede leer, borrar ni eliminar la colección, ni tocar otras bases o colecciones.
const usuario = Buffer.from(B64_USUARIO, "base64").toString();
const clave = Buffer.from(B64_CLAVE, "base64").toString();
const base = Buffer.from(B64_BASE, "base64").toString();
const admin = db.getSiblingDB("admin");
const rol = "craftcito_outbox_writer";
const privilegios = [{
  resource: { db: base, collection: "eventos" },
  actions: ["insert", "update", "createIndex", "createCollection"],
}];

if (admin.getRole(rol)) {
  admin.updateRole(rol, { privileges: privilegios, roles: [] });
} else {
  admin.createRole({ role: rol, privileges: privilegios, roles: [] });
}
const roles = [{ role: rol, db: "admin" }];
if (admin.getUser(usuario)) {
  admin.updateUser(usuario, { pwd: clave, roles: roles });
} else {
  admin.createUser({ user: usuario, pwd: clave, roles: roles });
}
const info = admin.getUser(usuario, { showPrivileges: true });
print("MongoDB: usuario " + usuario + " con roles " + JSON.stringify(info.roles.map(r => r.role)));
