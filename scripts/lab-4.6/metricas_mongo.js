// Lab 4.6 MongoDB: metricas y validacion
// Uso: docker exec dba-u4-mongo mongosh --quiet --file /tmp/metricas_mongo.js
const bd = db.getSiblingDB("BDventas");
print("=== Version y tamano ===");
print("version = " + db.version());
const st = bd.stats();
printjson({ objetos: st.objects, dataSize: st.dataSize, storageSize: st.storageSize, indexSize: st.indexSize, indices: st.indexes });
print("=== serverStatus: conexiones, operaciones y cache ===");
const ss = db.serverStatus();
printjson({ conexiones: ss.connections, opcounters: ss.opcounters, cache_bytes_en_cache: ss.wiredTiger.cache["bytes currently in the cache"], cache_max_bytes: ss.wiredTiger.cache["maximum bytes configured"] });
print("=== validate de Ventas ===");
const v = bd.runCommand({ validate: "Ventas" });
printjson({ valid: v.valid, nrecords: v.nrecords, nIndexes: v.nIndexes, errors: v.errors, warnings: v.warnings });