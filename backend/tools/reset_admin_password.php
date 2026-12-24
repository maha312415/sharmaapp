<?php
declare(strict_types=1);

/**
 * Resets the password of ANY user from the server (use when the only administrator is locked out).
 *   php tools/reset_admin_password.php --username=owner
 * The user must set a new password at next sign-in. All their sessions are signed out.
 */
if (PHP_SAPI !== 'cli') {
    exit('CLI only.');
}
require dirname(__DIR__) . '/src/autoload.php';

use VS\Database\Connection;
use VS\Http\ApiException;
use VS\Validation\Validator;

$opt = getopt('', ['username:']);
$username = $opt['username'] ?? trim((string) readline('Username: '));
$password = getenv('ADMIN_PASSWORD') ?: null;
if ($password === null) {
    fwrite(STDOUT, 'New temporary password (typed text may be visible on some hosts): ');
    $hidden = DIRECTORY_SEPARATOR === '/' && function_exists('system')
        && function_exists('posix_isatty') && posix_isatty(STDIN);
    $hidden && system('stty -echo');
    $password = rtrim((string) fgets(STDIN), "\r\n");
    $hidden && system('stty echo') && print(PHP_EOL);
}

try {
    $v = new Validator();
    $v->password($password, 'password', $username);
    $v->check();
} catch (ApiException $e) {
    fwrite(STDERR, implode("\n", $e->extra['fields']) . "\n");
    exit(1);
}

$db = new Connection();
$user = $db->one('SELECT id FROM users WHERE username = ? AND deleted_at IS NULL', [$username]);
if (!$user) {
    fwrite(STDERR, "No such user.\n");
    exit(1);
}
$db->transaction(function () use ($db, $user, $username, $password): void {
    $db->run(
        'UPDATE users SET password_hash = ?, must_change_password = 1, is_active = 1, failed_login_count = 0,
                locked_until = NULL, password_changed_at = UTC_TIMESTAMP() WHERE id = ?',
        [password_hash($password, PASSWORD_DEFAULT), $user['id']]
    );
    $db->run('UPDATE user_sessions SET revoked_at = UTC_TIMESTAMP() WHERE user_id = ? AND revoked_at IS NULL', [$user['id']]);
    $db->run('DELETE FROM login_attempts WHERE username = ?', [$username]);
    $db->run("UPDATE password_reset_requests SET status = 'completed', handled_at = UTC_TIMESTAMP() WHERE user_id = ? AND status = 'pending'", [$user['id']]);
    $db->run("INSERT INTO activity_logs (user_id, username, action, entity_type, entity_id, ip_address) VALUES (?, ?, 'user.password_reset_cli', 'user', ?, 'cli')", [$user['id'], $username, $user['id']]);
});
echo "Password reset. '{$username}' must choose a new password at next sign-in.\n";
