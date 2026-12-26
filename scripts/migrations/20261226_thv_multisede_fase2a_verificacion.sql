-- SOLO LECTURA. Ejecutar después de la migración en desarrollo.
SELECT e.id,e.codigo,e.activo,e.es_productivo,e.permite_facturacion_real,
       s.codigo AS sede,s.operacion_habilitada
FROM entornos e LEFT JOIN sedes_veterinarias s ON s.entorno_id=e.id
ORDER BY e.id;

SELECT i.id,i.entorno_id,i.nombre,iv.tipo,iv.sede_entorno_id,
       (SELECT COUNT(*) FROM inventario_productos ip WHERE ip.inventario_id=i.id) AS productos_asociados,
       (SELECT COUNT(*) FROM movimientos_inventario mi WHERE mi.inventario_id=i.id) AS movimientos
FROM inventarios i LEFT JOIN inventarios_veterinarios iv ON iv.inventario_id=i.id
ORDER BY i.entorno_id,i.id;

SELECT e.codigo,
       (SELECT COUNT(*) FROM usuarios_entornos u WHERE u.entorno_id=e.id) AS membresias,
       (SELECT COUNT(*) FROM propietarios_entornos p WHERE p.entorno_id=e.id) AS propietarios,
       (SELECT COUNT(*) FROM animales a WHERE a.entorno_id=e.id) AS pacientes,
       (SELECT COUNT(*) FROM ventas v WHERE v.entorno_id=e.id) AS ventas,
       (SELECT COUNT(*) FROM configuraciones_entorno c WHERE c.entorno_id=e.id) AS configuraciones,
       (SELECT COUNT(*) FROM venta_secuencias s WHERE s.entorno_id=e.id) AS secuencias
FROM entornos e WHERE e.codigo='TU_HUELLA_VET_ALPALLANA';
