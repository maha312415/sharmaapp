<?php
declare(strict_types=1);

namespace VS\Services;

use VS\Database\Connection;
use VS\Http\Request;

/** Append-only audit trail. Never pass passwords or tokens in $details. */
final class ActivityLogger
{
    public function __construct(private Connection $db)
    {
    }

    public function log(Request $request, string $action, ?string $entity = null, ?int $entityId = null, array $details = [], ?array $actor = null): void
    {
        $actor ??= $request->user;
        $this->db->run(
            'INSERT INTO activity_logs (user_id, username, action, entity_type, entity_id, details, ip_address, user_agent)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
            [
                $actor['id'] ?? null, $actor['username'] ?? null, $action, $entity, $entityId,
                $details === [] ? null : json_encode($details, JSON_UNESCAPED_UNICODE | JSON_INVALID_UTF8_SUBSTITUTE),
                $request->ip(), $request->userAgent(),
            ]
        );
    }
}
