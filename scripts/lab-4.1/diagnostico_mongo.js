// Laboratorio 4.1: Diagnostico inicial en MongoDB (sin indices secundarios)
use("BDventas");

print("=== VERSION MONGODB ===");
print(db.version());

print("=== EXPLAIN POR CLIENTE (SIN INDICE) ===");
const planCliente = db.Ventas.find({ idcliente: 101 }).explain("executionStats");
printjson({
  queryPlanner: planCliente.queryPlanner.winningPlan,
  executionStats: {
    executionSuccess: planCliente.executionStats.executionSuccess,
    nReturned: planCliente.executionStats.nReturned,
    executionTimeMillis: planCliente.executionStats.executionTimeMillis,
    totalKeysExamined: planCliente.executionStats.totalKeysExamined,
    totalDocsExamined: planCliente.executionStats.totalDocsExamined,
    executionStages: planCliente.executionStats.executionStages.stage
  }
});

print("=== THROUGHPUT (MUESTRA 1 Y MUESTRA 2) ===");
const adminDb = db.getSiblingDB("admin");
const t1 = Date.now();
const op1 = adminDb.runCommand({ serverStatus: 1 }).opcounters;
for (let i = 1; i <= 10; i++) {
  db.Ventas.find({ idcliente: 100 + i }).toArray();
}
sleep(2000);
const t2 = Date.now();
const op2 = adminDb.runCommand({ serverStatus: 1 }).opcounters;
const seg = (t2 - t1) / 1000.0;
printjson({
  segundos_transcurridos: seg,
  opcounters_inicio: op1,
  opcounters_fin: op2,
  queries_en_intervalo: Number(op2.query - op1.query),
  queries_por_segundo: Number(((op2.query - op1.query) / seg).toFixed(2))
});

print("=== MEMORIA, CACHE WIREDTIGER, CONEXIONES Y TAMANO ===");
const st = adminDb.runCommand({ serverStatus: 1 });
const statsBd = db.stats();
const statsCol = db.Ventas.stats();
printjson({
  mem: st.mem,
  wiredTiger_cache: {
    bytes_in_cache: st.wiredTiger.cache["bytes currently in the cache"],
    max_bytes_configured: st.wiredTiger.cache["maximum bytes configured"],
    pages_read_into_cache: st.wiredTiger.cache["pages read into cache"],
    pages_written_from_cache: st.wiredTiger.cache["pages written from cache"]
  },
  connections: st.connections,
  bd_stats: {
    db: statsBd.db,
    collections: statsBd.collections,
    objects: statsBd.objects,
    dataSize: statsBd.dataSize,
    storageSize: statsBd.storageSize,
    indexSize: statsBd.indexSize
  },
  coleccion_stats: {
    ns: statsCol.ns,
    count: statsCol.count,
    size: statsCol.size,
    avgObjSize: statsCol.avgObjSize,
    storageSize: statsCol.storageSize,
    totalIndexSize: statsCol.totalIndexSize
  }
});
