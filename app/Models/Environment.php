<?php

namespace App\Models;

use App\Core\Model;

class Environment extends Model
{
    // Fase 2A: la reserva sigue cerrada incluso si se activa por error en BD.
    public const RESERVED_VETERINARY_CODE = 'TU_HUELLA_VET_ALPALLANA';

    public function activeForOperations(int $environmentId): ?array
    {
        $stmt = $this->db->prepare(
            "SELECT e.id,e.codigo
             FROM entornos e
             WHERE e.id=:id AND e.activo=1 AND e.deleted_at IS NULL
               AND e.codigo<>:reservado"
        );
        $stmt->execute(['id' => $environmentId, 'reservado' => self::RESERVED_VETERINARY_CODE]);
        return $stmt->fetch() ?: null;
    }

    public function forUser(int $userId): array
    {
        $stmt = $this->db->prepare(
            "SELECT e.id,e.nombre,e.codigo,e.logo_path,e.color_primario,e.color_secundario,
                    e.es_productivo,e.permite_facturacion_real,
                    te.codigo AS tipo_codigo,te.nombre AS tipo_nombre,
                    ue.es_predeterminado
             FROM usuarios_entornos ue
             INNER JOIN entornos e ON e.id=ue.entorno_id
             INNER JOIN tipos_entorno te ON te.id=e.tipo_entorno_id
             WHERE ue.usuario_id=:usuario
               AND ue.activo=1
               AND e.activo=1
               AND e.deleted_at IS NULL
               AND e.codigo<>:reservado
             ORDER BY ue.es_predeterminado DESC,e.nombre"
        );
        $stmt->execute(['usuario' => $userId, 'reservado' => self::RESERVED_VETERINARY_CODE]);
        return $stmt->fetchAll();
    }

    public function findForUser(int $userId, int $environmentId): ?array
    {
        foreach ($this->forUser($userId) as $environment) {
            if ((int)$environment['id'] === $environmentId) return $environment;
        }
        return null;
    }

    public function allActive(): array
    {
        $stmt = $this->db->prepare(
            "SELECT e.*,te.codigo AS tipo_codigo,te.nombre AS tipo_nombre
             FROM entornos e
             INNER JOIN tipos_entorno te ON te.id=e.tipo_entorno_id
             WHERE e.activo=1 AND e.deleted_at IS NULL AND e.codigo<>:reservado
             ORDER BY e.nombre"
        );
        $stmt->execute(['reservado' => self::RESERVED_VETERINARY_CODE]);
        return $stmt->fetchAll();
    }
}
