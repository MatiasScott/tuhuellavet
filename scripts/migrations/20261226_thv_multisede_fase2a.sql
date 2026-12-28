-- Axxis v2.0.0 / Fase 2A - SOLO copia de desarrollo del dump auditado.
-- No importar el dump DDL sobre datos existentes. No usar en producción.
-- MySQL 8.0.46; ejecutar con un cliente compatible con DELIMITER.
-- DDL aditivo (autocommit de MySQL). DML transaccional; ante error se revierte.
-- Las tablas nuevas pueden permanecer vacías si la validación rechaza el DML.

CREATE TABLE IF NOT EXISTS sedes_veterinarias (
    entorno_id BIGINT UNSIGNED NOT NULL,
    codigo VARCHAR(30) NOT NULL,
    nombre VARCHAR(100) NOT NULL,
    operacion_habilitada TINYINT(1) NOT NULL DEFAULT 0,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (entorno_id),
    UNIQUE KEY uq_sede_vet_codigo (codigo),
    CONSTRAINT fk_sede_vet_entorno FOREIGN KEY (entorno_id) REFERENCES entornos(id),
    CONSTRAINT chk_sede_vet_codigo CHECK (codigo IN ('MATRIZ','ALPALLANA')),
    CONSTRAINT chk_sede_vet_operacion CHECK (operacion_habilitada IN (0,1))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS inventarios_veterinarios (
    inventario_id BIGINT UNSIGNED NOT NULL,
    sede_entorno_id BIGINT UNSIGNED NULL,
    tipo ENUM('CENTRAL','PRINCIPAL','FARMACIA','BODEGA','VETERINARIA','HOSPITALIZACION') NOT NULL,
    central_unico TINYINT GENERATED ALWAYS AS (CASE WHEN tipo='CENTRAL' THEN 1 ELSE NULL END) STORED,
    PRIMARY KEY (inventario_id),
    UNIQUE KEY uq_inv_vet_sede_tipo (sede_entorno_id,tipo),
    UNIQUE KEY uq_inv_vet_central (central_unico),
    CONSTRAINT fk_inv_vet_inventario FOREIGN KEY (inventario_id) REFERENCES inventarios(id),
    CONSTRAINT fk_inv_vet_sede FOREIGN KEY (sede_entorno_id) REFERENCES sedes_veterinarias(entorno_id),
    CONSTRAINT chk_inv_vet_sede CHECK (
        (tipo='CENTRAL' AND sede_entorno_id IS NULL)
        OR (tipo<>'CENTRAL' AND sede_entorno_id IS NOT NULL)
    )
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

DROP PROCEDURE IF EXISTS axxis_thv_multisede_fase2a;
DELIMITER $$
CREATE PROCEDURE axxis_thv_multisede_fase2a()
BEGIN
    DECLARE matriz BIGINT UNSIGNED DEFAULT NULL;
    DECLARE alpallana BIGINT UNSIGNED DEFAULT NULL;
    DECLARE empresa BIGINT UNSIGNED DEFAULT NULL;
    DECLARE tipo_veterinario SMALLINT UNSIGNED DEFAULT NULL;
    DECLARE inv_principal BIGINT UNSIGNED DEFAULT NULL;
    DECLARE inv_farmacia BIGINT UNSIGNED DEFAULT NULL;
    DECLARE inv_bodega BIGINT UNSIGNED DEFAULT NULL;
    DECLARE inv_veterinaria BIGINT UNSIGNED DEFAULT NULL;
    DECLARE inv_hospitalizacion BIGINT UNSIGNED DEFAULT NULL;
    DECLARE cuenta INT DEFAULT 0;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    -- El inventario global y el principal de Matriz fueron confirmados
    -- por el responsable. Validar el ámbito real antes de clasificar IDs.
    SELECT e.id,e.empresa_id,e.tipo_entorno_id INTO matriz,empresa,tipo_veterinario
      FROM entornos e JOIN tipos_entorno t ON t.id=e.tipo_entorno_id
      WHERE e.id=1 AND e.codigo='TU_HUELLA_VET' AND t.codigo='VETERINARIA'
        AND e.activo=1 AND e.deleted_at IS NULL
      FOR UPDATE;
    IF matriz IS NULL OR empresa<>1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Matriz no coincide con el entorno auditado (id 1, empresa 1).';
    END IF;

    -- Resolver las áreas por identidad funcional, nunca por IDs de otro snapshot.
    IF (SELECT COUNT(*) FROM inventarios WHERE entorno_id=matriz AND activo=1)<>6
       OR (SELECT COUNT(*) FROM inventarios WHERE entorno_id=matriz AND activo=1 AND id=1 AND nombre='Inventario principal')<>1
       OR (SELECT COUNT(*) FROM inventarios WHERE entorno_id=matriz AND activo=1 AND nombre='Inventario principal')<>1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Inventario central o cantidad de inventarios activos de Matriz inconsistente.';
    END IF;

    SELECT COUNT(*), MIN(id) INTO cuenta, inv_principal
    FROM inventarios WHERE entorno_id=matriz AND activo=1 AND nombre='Inventario Tu Huella Vet';
    IF cuenta<>1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Inventario PRINCIPAL de Matriz ausente o ambiguo.';
    END IF;

    SELECT COUNT(*), MIN(id) INTO cuenta, inv_farmacia
    FROM inventarios WHERE entorno_id=matriz AND activo=1 AND nombre='Inventario Tu Huella Vet - Farmacia';
    IF cuenta<>1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Inventario FARMACIA de Matriz ausente o ambiguo.';
    END IF;

    SELECT COUNT(*), MIN(id) INTO cuenta, inv_bodega
    FROM inventarios WHERE entorno_id=matriz AND activo=1 AND nombre='Inventario Tu Huella Vet - Bodega';
    IF cuenta<>1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Inventario BODEGA de Matriz ausente o ambiguo.';
    END IF;

    SELECT COUNT(*), MIN(id) INTO cuenta, inv_veterinaria
    FROM inventarios WHERE entorno_id=matriz AND activo=1 AND nombre='Inventario Tu Huella Vet - Veterinaria';
    IF cuenta<>1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Inventario VETERINARIA de Matriz ausente o ambiguo.';
    END IF;

    SELECT COUNT(*), MIN(id) INTO cuenta, inv_hospitalizacion
    FROM inventarios WHERE entorno_id=matriz AND activo=1 AND nombre='Inventario Tu Huella Vet - Hospitalización';
    IF cuenta<>1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Inventario HOSPITALIZACION de Matriz ausente o ambiguo.';
    END IF;

    -- Reservar exclusivamente el nuevo contexto; no copiar configuración,
    -- personas, permisos, facturación ni secuencias de otro contexto.
    SELECT COUNT(*) INTO cuenta FROM entornos WHERE codigo='TU_HUELLA_VET_ALPALLANA';
    IF cuenta=0 THEN
        IF (SELECT COUNT(*) FROM sedes_veterinarias)<>0
           OR (SELECT COUNT(*) FROM inventarios_veterinarios)<>0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Existen metadatos multisede previos sin el contexto esperado.';
        END IF;

        INSERT INTO entornos (
            empresa_id,tipo_entorno_id,nombre,codigo,descripcion,
            logo_path,color_primario,color_secundario,es_productivo,permite_facturacion_real,activo
        )
        SELECT empresa_id,tipo_entorno_id,'Tu Huella Vet - Alpallana','TU_HUELLA_VET_ALPALLANA',
            'Sede reservada. No operativa hasta aprobacion de la version multisede.',
            logo_path,color_primario,color_secundario,0,0,0
        FROM entornos WHERE id=matriz;
        SET alpallana=LAST_INSERT_ID();

        INSERT INTO sedes_veterinarias (entorno_id,codigo,nombre,operacion_habilitada)
        VALUES (matriz,'MATRIZ','Matriz',1),(alpallana,'ALPALLANA','Alpallana',0);

        INSERT INTO inventarios_veterinarios (inventario_id,sede_entorno_id,tipo)
        VALUES (1,NULL,'CENTRAL'),(inv_principal,matriz,'PRINCIPAL'),(inv_farmacia,matriz,'FARMACIA'),
               (inv_bodega,matriz,'BODEGA'),(inv_veterinaria,matriz,'VETERINARIA'),(inv_hospitalizacion,matriz,'HOSPITALIZACION');

        INSERT INTO inventarios (entorno_id,nombre,descripcion,activo)
        VALUES
            (alpallana,'Inventario Tu Huella Vet Alpallana - Principal','Area operativa Alpallana',1),
            (alpallana,'Inventario Tu Huella Vet Alpallana - Farmacia','Area operativa Alpallana',1),
            (alpallana,'Inventario Tu Huella Vet Alpallana - Bodega','Area operativa Alpallana',1),
            (alpallana,'Inventario Tu Huella Vet Alpallana - Veterinaria','Area operativa Alpallana',1),
            (alpallana,'Inventario Tu Huella Vet Alpallana - Hospitalización','Area operativa Alpallana',1);

        INSERT INTO inventarios_veterinarios (inventario_id,sede_entorno_id,tipo)
        SELECT id,alpallana,CASE nombre
            WHEN 'Inventario Tu Huella Vet Alpallana - Principal' THEN 'PRINCIPAL'
            WHEN 'Inventario Tu Huella Vet Alpallana - Farmacia' THEN 'FARMACIA'
            WHEN 'Inventario Tu Huella Vet Alpallana - Bodega' THEN 'BODEGA'
            WHEN 'Inventario Tu Huella Vet Alpallana - Veterinaria' THEN 'VETERINARIA'
            WHEN 'Inventario Tu Huella Vet Alpallana - Hospitalización' THEN 'HOSPITALIZACION'
            END
        FROM inventarios WHERE entorno_id=alpallana;
    ELSEIF cuenta=1 THEN
        -- Una repetición solo verifica el resultado de esta fase.
        -- Nunca adoptar/modificar un contexto creado por otros medios.
        SELECT e.id INTO alpallana FROM entornos e
        JOIN sedes_veterinarias s ON s.entorno_id=e.id
        WHERE e.codigo='TU_HUELLA_VET_ALPALLANA'
          AND e.empresa_id=empresa AND e.tipo_entorno_id=tipo_veterinario
          AND e.activo=0 AND e.es_productivo=0 AND e.permite_facturacion_real=0
          AND e.deleted_at IS NULL AND s.codigo='ALPALLANA' AND s.operacion_habilitada=0
        FOR UPDATE;
        IF alpallana IS NULL THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Alpallana ya existe sin la reserva exacta requerida. No se modifica.';
        END IF;
    ELSE
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Hay mas de un contexto con el codigo reservado de Alpallana.';
    END IF;

    -- Verificar todas las relaciones antes de confirmar; no reconciliar
    -- stock mediante ajustes ni modificar movimientos históricos.
    IF (SELECT COUNT(*) FROM sedes_veterinarias)<>2
       OR (SELECT COUNT(*) FROM sedes_veterinarias WHERE entorno_id=matriz AND codigo='MATRIZ' AND operacion_habilitada=1)<>1
       OR (SELECT COUNT(*) FROM inventarios_veterinarios)<>11
       OR (SELECT COUNT(*) FROM inventarios_veterinarios WHERE inventario_id=1 AND tipo='CENTRAL' AND sede_entorno_id IS NULL)<>1
       OR (SELECT COUNT(*) FROM inventarios_veterinarios WHERE sede_entorno_id=matriz AND (
            (inventario_id=inv_principal AND tipo='PRINCIPAL') OR
            (inventario_id=inv_farmacia AND tipo='FARMACIA') OR
            (inventario_id=inv_bodega AND tipo='BODEGA') OR
            (inventario_id=inv_veterinaria AND tipo='VETERINARIA') OR
            (inventario_id=inv_hospitalizacion AND tipo='HOSPITALIZACION')
       ))<>5
       OR (SELECT COUNT(*) FROM inventarios WHERE entorno_id=alpallana)<>5
       OR (SELECT COUNT(*) FROM inventarios_veterinarios iv JOIN inventarios i ON i.id=iv.inventario_id
           WHERE iv.sede_entorno_id=alpallana AND i.entorno_id=alpallana AND i.activo=1 AND (
            (iv.tipo='PRINCIPAL' AND i.nombre='Inventario Tu Huella Vet Alpallana - Principal') OR
            (iv.tipo='FARMACIA' AND i.nombre='Inventario Tu Huella Vet Alpallana - Farmacia') OR
            (iv.tipo='BODEGA' AND i.nombre='Inventario Tu Huella Vet Alpallana - Bodega') OR
            (iv.tipo='VETERINARIA' AND i.nombre='Inventario Tu Huella Vet Alpallana - Veterinaria') OR
            (iv.tipo='HOSPITALIZACION' AND i.nombre='Inventario Tu Huella Vet Alpallana - Hospitalización')
       ))<>5
       OR EXISTS (SELECT 1 FROM inventario_productos ip JOIN inventarios i ON i.id=ip.inventario_id WHERE i.entorno_id=alpallana)
       OR EXISTS (SELECT 1 FROM movimientos_inventario mi JOIN inventarios i ON i.id=mi.inventario_id WHERE i.entorno_id=alpallana)
       OR EXISTS (SELECT 1 FROM usuarios_entornos WHERE entorno_id=alpallana)
       OR EXISTS (SELECT 1 FROM usuarios_entornos_roles WHERE entorno_id=alpallana)
       OR EXISTS (SELECT 1 FROM propietarios_entornos WHERE entorno_id=alpallana)
       OR EXISTS (SELECT 1 FROM animales WHERE entorno_id=alpallana)
       OR EXISTS (SELECT 1 FROM ventas WHERE entorno_id=alpallana)
       OR EXISTS (SELECT 1 FROM venta_secuencias WHERE entorno_id=alpallana)
       OR EXISTS (SELECT 1 FROM configuraciones_entorno WHERE entorno_id=alpallana)
    THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='La reserva multisede no coincide con una sede vacia y bloqueada.';
    END IF;

    COMMIT;
    SELECT 'FASE 2A RESERVADA - NO OPERATIVA' AS resultado,matriz AS matriz_id,alpallana AS alpallana_id;
END$$
DELIMITER ;
CALL axxis_thv_multisede_fase2a();
DROP PROCEDURE axxis_thv_multisede_fase2a;
