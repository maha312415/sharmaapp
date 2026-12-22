<?php
declare(strict_types=1);

namespace VS\Middleware;

use VS\Config\Config;
use VS\Database\Connection;
use VS\Http\ApiException;
use VS\Http\Request;

final class AuthMiddleware
{
    public function __construct(private Connection $db)
    {
    }

    public function handle(Request $request, bool $adminOnly, bool $allowPasswordChangePending): void
    {
        $token = $request->bearerToken();
        $row = $token === null ? null : $this->db->one(
            'SELECT s.id AS session_id, u.* FROM user_sessions s JOIN users u ON u.id = s.user_id
              WHERE s.token_hash = ? AND s.revoked_at IS NULL AND s.expires_at > UTC_TIMESTAMP()
                AND s.last_used_at > UTC_TIMESTAMP() - INTERVAL ? HOUR
                AND u.is_active = 1 AND u.deleted_at IS NULL',
            [hash('sha256', $token), max(1, Config::int('SESSION_IDLE_HOURS', 72))]
        );
        if ($row === null) {
            throw new ApiException(401, 'UNAUTHENTICATED', 'Please sign in.', [], ['WWW-Authenticate' => 'Bearer']);
        }
        $request->sessionId = (int) $row['session_id'];
        unset($row['session_id']);
        $request->user = $row;
        $this->db->run('UPDATE user_sessions SET last_used_at = UTC_TIMESTAMP() WHERE id = ?', [$request->sessionId]);

        if ($row['must_change_password'] && !$allowPasswordChangePending) {
            throw new ApiException(403, 'PASSWORD_CHANGE_REQUIRED', 'Change your temporary password to continue.');
        }
        if ($adminOnly && $row['role'] !== 'admin') {
            throw ApiException::forbidden('Only an administrator can do this.');
        }
    }
}
