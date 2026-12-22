<?php
declare(strict_types=1);

namespace VS\Services;

use VS\Config\Config;
use VS\Database\Connection;
use VS\Http\ApiException;
use VS\Http\Request;
use VS\Repositories\UserRepository;
use VS\Validation\Validator;

final class AuthService
{
    public function __construct(
        private Connection $db,
        private UserRepository $users,
        private ActivityLogger $logger
    ) {
    }

    public function login(Request $request): array
    {
        $in = $request->json();
        $username = is_string($in['username'] ?? null) ? trim($in['username']) : '';
        $password = is_string($in['password'] ?? null) ? $in['password'] : '';
        $v = new Validator();
        if ($username === '') {
            $v->fail('username', 'This field is required.');
        }
        if ($password === '') {
            $v->fail('password', 'This field is required.');
        }
        $v->check();
        $username = mb_substr(mb_scrub($username), 0, 50);
        $ip = $request->ip();

        $attemptId = $this->reserveAttempt($username, $ip);
        $user = $this->users->findByUsername($username);

        // Always verify against some hash so unknown usernames take as long as known ones.
        static $dummy = null;
        $hash = $user['password_hash'] ?? ($dummy ??= password_hash(bin2hex(random_bytes(16)), PASSWORD_DEFAULT));
        $valid = password_verify($password, $hash) && $user !== null;

        if ($user !== null && $user['locked_until'] !== null && $user['locked_until'] > gmdate('Y-m-d H:i:s')) {
            throw $this->tooMany();
        }
        if (!$valid) {
            if ($user !== null) {
                // MySQL evaluates SET left to right, so the second expression sees the new count.
                $this->db->run(
                    'UPDATE users SET failed_login_count = failed_login_count + 1,
                        locked_until = IF(failed_login_count >= ?, UTC_TIMESTAMP() + INTERVAL ? MINUTE, locked_until)
                     WHERE id = ?',
                    [Config::int('LOGIN_ACCOUNT_MAX_FAILURES', 20), Config::int('LOGIN_WINDOW_MINUTES', 15), $user['id']]
                );
            }
            $this->logger->log($request, 'auth.login_failed', 'user', $user ? (int) $user['id'] : null, ['username' => $username]);
            throw new ApiException(401, 'INVALID_CREDENTIALS', 'Incorrect username or password.');
        }
        if (!$user['is_active']) {
            // Told only to someone who knows the password.
            $this->logger->log($request, 'auth.login_inactive', 'user', (int) $user['id'], [], $user);
            throw new ApiException(403, 'ACCOUNT_INACTIVE', 'This account is deactivated. Contact the administrator.');
        }

        $this->db->run('UPDATE login_attempts SET was_success = 1 WHERE id = ?', [$attemptId]);
        $this->db->run('DELETE FROM login_attempts WHERE username = ? AND ip_address = ? AND was_success = 0', [$username, $ip]);

        $token = bin2hex(random_bytes(32));
        $hours = max(1, Config::int('SESSION_TTL_HOURS', 168));
        $label = is_string($in['device_label'] ?? null) ? mb_substr(mb_scrub($in['device_label']), 0, 100) : null;

        $this->db->transaction(function () use ($request, $user, $token, $hours, $label, $password): void {
            $this->db->run(
                'INSERT INTO user_sessions (user_id, token_hash, device_label, ip_address, user_agent, created_at, last_used_at, expires_at)
                 VALUES (?, ?, ?, ?, ?, UTC_TIMESTAMP(), UTC_TIMESTAMP(), UTC_TIMESTAMP() + INTERVAL ? HOUR)',
                [$user['id'], hash('sha256', $token), $label, $request->ip(), $request->userAgent(), $hours]
            );
            $this->db->run(
                'UPDATE users SET failed_login_count = 0, locked_until = NULL, last_login_at = UTC_TIMESTAMP() WHERE id = ?',
                [$user['id']]
            );
            if (password_needs_rehash($user['password_hash'], PASSWORD_DEFAULT)) {
                $this->db->run('UPDATE users SET password_hash = ? WHERE id = ?', [password_hash($password, PASSWORD_DEFAULT), $user['id']]);
            }
            $this->logger->log($request, 'auth.login', 'user', (int) $user['id'], [], $user);
        });

        return [
            'token' => $token,
            'token_type' => 'Bearer',
            'expires_at' => gmdate('Y-m-d\TH:i:s\Z', time() + $hours * 3600),
            'user' => UserRepository::present($this->users->find((int) $user['id'])),
        ];
    }

    /**
     * Records the attempt BEFORE checking the password, so parallel guesses
     * cannot all slip under the limit.
     */
    private function reserveAttempt(string $username, string $ip): int
    {
        $window = max(1, Config::int('LOGIN_WINDOW_MINUTES', 15));
        $this->db->run(
            'INSERT INTO login_attempts (username, ip_address, was_success, attempted_at) VALUES (?, ?, 0, UTC_TIMESTAMP())',
            [$username, $ip]
        );
        $id = $this->db->lastId();
        $since = 'was_success = 0 AND attempted_at > UTC_TIMESTAMP() - INTERVAL ? MINUTE';
        $pair = (int) $this->db->value("SELECT COUNT(*) FROM login_attempts WHERE username = ? AND ip_address = ? AND {$since}", [$username, $ip, $window]);
        $perIp = (int) $this->db->value("SELECT COUNT(*) FROM login_attempts WHERE ip_address = ? AND {$since}", [$ip, $window]);
        // Counted for unknown usernames too, so the limit does not reveal which accounts exist.
        $perName = (int) $this->db->value("SELECT COUNT(*) FROM login_attempts WHERE username = ? AND {$since}", [$username, $window]);
        if ($pair > Config::int('LOGIN_MAX_FAILURES', 5) || $perIp > Config::int('LOGIN_IP_MAX_FAILURES', 30)
            || $perName > Config::int('LOGIN_ACCOUNT_MAX_FAILURES', 20)) {
            $this->db->run('DELETE FROM login_attempts WHERE id = ?', [$id]); // do not extend the block
            throw $this->tooMany();
        }
        return $id;
    }

    private function tooMany(): ApiException
    {
        $seconds = max(1, Config::int('LOGIN_WINDOW_MINUTES', 15)) * 60;
        return new ApiException(429, 'TOO_MANY_ATTEMPTS', 'Too many failed attempts. Try again later.', [], ['Retry-After' => (string) $seconds]);
    }

    public function logout(Request $request): array
    {
        $this->db->run('UPDATE user_sessions SET revoked_at = UTC_TIMESTAMP() WHERE id = ?', [$request->sessionId]);
        $this->logger->log($request, 'auth.logout', 'user', (int) $request->user['id']);
        return ['logged_out' => true];
    }

    public function changePassword(Request $request): array
    {
        $in = $request->json();
        $v = new Validator();
        $current = is_string($in['current_password'] ?? null) ? $in['current_password'] : '';
        $new = $v->password($in['new_password'] ?? null, 'new_password', $request->user['username']);
        if (!password_verify($current, $request->user['password_hash'])) {
            $v->fail('current_password', 'Current password is incorrect.');
        } elseif ($new === $current) {
            $v->fail('new_password', 'Choose a password different from the current one.');
        }
        $v->check();

        $this->db->transaction(function () use ($request, $new): void {
            $id = (int) $request->user['id'];
            $this->users->setPassword($id, $new, false);
            $this->users->revokeSessions($id, $request->sessionId); // sign out other devices
            $this->logger->log($request, 'auth.password_changed', 'user', $id);
        });
        return ['password_changed' => true];
    }

    /** Same answer whether or not the username exists. */
    public function forgotPassword(Request $request): array
    {
        $v = new Validator();
        $username = $v->text($request->json()['username'] ?? null, 'username', 50, true);
        $v->check();

        $recent = (int) $this->db->value(
            "SELECT COUNT(*) FROM activity_logs WHERE action = 'auth.forgot_password' AND ip_address = ?
              AND created_at > UTC_TIMESTAMP() - INTERVAL 1 HOUR",
            [$request->ip()]
        );
        if ($recent >= Config::int('FORGOT_MAX_PER_HOUR', 5)) {
            throw new ApiException(429, 'TOO_MANY_REQUESTS', 'Too many requests. Try again later.', [], ['Retry-After' => '3600']);
        }

        $this->db->transaction(function () use ($request, $username): void {
            $user = $this->users->findByUsername($username, true); // row lock prevents duplicate pending requests
            if ($user && $user['is_active'] && !$this->db->value(
                "SELECT id FROM password_reset_requests WHERE user_id = ? AND status = 'pending' LIMIT 1",
                [$user['id']]
            )) {
                $this->db->run(
                    'INSERT INTO password_reset_requests (user_id, requested_ip, requested_at) VALUES (?, ?, UTC_TIMESTAMP())',
                    [$user['id'], $request->ip()]
                );
            }
            $this->logger->log($request, 'auth.forgot_password', 'user', $user ? (int) $user['id'] : null, ['username' => $username]);
        });

        return ['message' => 'If this account exists, the administrator has been notified.'];
    }
}
