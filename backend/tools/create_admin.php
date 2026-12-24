<?php
declare(strict_types=1);

/**
 * Creates an administrator account from the command line.
 *   php tools/create_admin.php --username=owner --full-name="Owner Name" [--phone=9876543210]
 * The password is typed at a prompt (never put on the command line). For automation you may
 * instead set the ADMIN_PASSWORD environment variable.
 */
if (PHP_SAPI !== 'cli') {
    exit('CLI only.');
}
require dirname(__DIR__) . '/src/autoload.php';

use VS\Database\Connection;
use VS\Http\ApiException;
use VS\Validation\Validator;

function prompt_password(string $label): string
{
    fwrite(STDOUT, $label);
    $hidden = DIRECTORY_SEPARATOR === '/' && function_exists('system')
        && function_exists('posix_isatty') && posix_isatty(STDIN);
    if ($hidden) {
        system('stty -echo');
    }
    $line = rtrim((string) fgets(STDIN), "\r\n");
    if ($hidden) {
        system('stty echo');
        echo PHP_EOL;
    }
    return $line;
}

$opt = getopt('', ['username:', 'full-name:', 'phone::']);
$username = $opt['username'] ?? trim((string) readline('Username: '));
$fullName = $opt['full-name'] ?? trim((string) readline('Full name: '));
$phone = $opt['phone'] ?? null;
$password = getenv('ADMIN_PASSWORD') ?: null;
if ($password === null) {
    $password = prompt_password('Password (typed text may be visible on Windows): ');
    if ($password !== prompt_password('Repeat password: ')) {
        fwrite(STDERR, "Passwords do not match.\n");
        exit(1);
    }
}

try {
    $v = new Validator();
    $username = $v->username($username);
    $fullName = $v->text($fullName, 'full_name', 120, true);
    $phone = $v->phone($phone, 'phone');
    $v->password($password, 'password', (string) $username);
    $v->check();
} catch (ApiException $e) {
    foreach ($e->extra['fields'] as $field => $message) {
        fwrite(STDERR, "{$field}: {$message}\n");
    }
    exit(1);
}

$db = new Connection();
try {
    $db->run(
        "INSERT INTO users (username, password_hash, full_name, phone, role, password_changed_at)
         VALUES (?, ?, ?, ?, 'admin', UTC_TIMESTAMP())",
        [$username, password_hash($password, PASSWORD_DEFAULT), $fullName, $phone]
    );
} catch (PDOException $e) {
    fwrite(STDERR, (($e->errorInfo[1] ?? 0) === 1062 ? 'That username already exists.' : 'Database error: ' . $e->getMessage()) . "\n");
    exit(1);
}
$id = $db->lastId();
$db->run("INSERT INTO activity_logs (user_id, username, action, entity_type, entity_id, ip_address) VALUES (?, ?, 'user.create_cli', 'user', ?, 'cli')", [$id, $username, $id]);
echo "Administrator '{$username}' created (id {$id}).\n";
