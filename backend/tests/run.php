<?php
declare(strict_types=1);

/**
 * End-to-end API tests. Real MySQL, real PHP server, real HTTP requests; nothing is mocked.
 *
 *   TEST_DB_ADMIN_USER=root TEST_DB_ADMIN_PASS= php tests/run.php
 *
 * It creates a throwaway database (vs_api_test) and a limited database account with exactly the
 * grants from docs/02_DATABASE_ARCHITECTURE.md, then drops both. Your real database is not touched.
 * Set TEST_BASE_URL (and TEST_ENV_PATH) to test a server you started yourself, e.g. Apache.
 */
if (PHP_SAPI !== 'cli') {
    exit('CLI only.');
}

$root = dirname(__DIR__);
$passed = 0;
$failed = 0;
$failures = [];

function check(string $name, bool $ok, string $detail = ''): void
{
    global $passed, $failed, $failures;
    if ($ok) {
        $passed++;
        echo "  PASS  {$name}\n";
    } else {
        $failed++;
        $failures[] = $name;
        echo "  FAIL  {$name}" . ($detail !== '' ? "  -> {$detail}" : '') . "\n";
    }
}
function section(string $s): void { echo "\n== {$s} ==\n"; }
function brief(array $r): string { return "HTTP {$r['status']} " . substr($r['raw'], 0, 300); }

// ---------------------------------------------------------------- HTTP helpers
$GLOBALS['api_base'] = '';

function api(string $method, string $path, ?array $body = null, ?string $token = null, array $o = []): array
{
    $ch = curl_init($GLOBALS['api_base'] . $path);
    $headers = $o['headers'] ?? [];
    if ($token) {
        $headers[] = "Authorization: Bearer {$token}";
    }
    if (isset($o['multipart'])) {
        curl_setopt($ch, CURLOPT_POSTFIELDS, $o['multipart']);
    } elseif ($body !== null || isset($o['raw_body'])) {
        $headers[] = 'Content-Type: ' . ($o['content_type'] ?? 'application/json');
        curl_setopt($ch, CURLOPT_POSTFIELDS, $o['raw_body'] ?? json_encode($body, JSON_UNESCAPED_UNICODE));
    }
    $respHeaders = [];
    curl_setopt_array($ch, [
        CURLOPT_CUSTOMREQUEST => $method, CURLOPT_RETURNTRANSFER => true, CURLOPT_HTTPHEADER => $headers,
        CURLOPT_TIMEOUT => 30,
        CURLOPT_HEADERFUNCTION => function ($c, $h) use (&$respHeaders) {
            if (str_contains($h, ':')) {
                [$k, $v] = explode(':', $h, 2);
                $respHeaders[strtolower(trim($k))] = trim($v);
            }
            return strlen($h);
        },
    ]);
    $raw = (string) curl_exec($ch);
    $status = (int) curl_getinfo($ch, CURLINFO_HTTP_CODE);
    curl_close($ch);
    return ['status' => $status, 'raw' => $raw, 'json' => json_decode($raw, true), 'headers' => $respHeaders];
}

/** Sends several requests at the same moment. Each item: [method, path, body|null, token|null, options]. */
function parallel(array $items): array
{
    $mh = curl_multi_init();
    $handles = [];
    foreach ($items as $i => [$method, $path, $body, $token, $o]) {
        $ch = curl_init($GLOBALS['api_base'] . $path);
        $h = $token ? ["Authorization: Bearer {$token}"] : [];
        if (isset($o['multipart'])) {
            curl_setopt($ch, CURLOPT_POSTFIELDS, $o['multipart']);
        } elseif ($body !== null) {
            $h[] = 'Content-Type: application/json';
            curl_setopt($ch, CURLOPT_POSTFIELDS, json_encode($body, JSON_UNESCAPED_UNICODE));
        }
        curl_setopt_array($ch, [CURLOPT_CUSTOMREQUEST => $method, CURLOPT_RETURNTRANSFER => true, CURLOPT_HTTPHEADER => $h, CURLOPT_TIMEOUT => 60]);
        curl_multi_add_handle($mh, $ch);
        $handles[$i] = $ch;
    }
    do {
        curl_multi_exec($mh, $running);
        curl_multi_select($mh, 0.2);
    } while ($running > 0);
    $out = [];
    foreach ($handles as $i => $ch) {
        $raw = (string) curl_multi_getcontent($ch);
        $out[$i] = ['status' => (int) curl_getinfo($ch, CURLINFO_HTTP_CODE), 'raw' => $raw, 'json' => json_decode($raw, true)];
        curl_multi_remove_handle($mh, $ch);
    }
    return $out;
}

function login(string $u, string $p): array { return api('POST', '/api/auth/login', ['username' => $u, 'password' => $p]); }
function tokenOf(string $u, string $p): string
{
    $r = login($u, $p);
    if ($r['status'] !== 200) {
        fwrite(STDERR, "Setup login failed for {$u}: " . brief($r) . "\n");
        exit(2);
    }
    return $r['json']['data']['token'];
}
function pw(): string { return 'Tp' . bin2hex(random_bytes(6)) . '9x'; }
function code(array $r): ?string { return $r['json']['error']['code'] ?? null; }
function d(array $r): mixed { return $r['json']['data'] ?? null; }

// ---------------------------------------------------------------- environment setup
$suffix = '';
$ownServer = getenv('TEST_BASE_URL') === false;
$adminPdo = null;
$procs = [];
$dbName = 'vs_api_test';
$dbUser = 'vs_api_test';
$dbPass = bin2hex(random_bytes(12));
$tmp = sys_get_temp_dir() . '/vs_test_' . bin2hex(random_bytes(4));
mkdir($tmp . '/pdfs', 0777, true); chmod($tmp, 0777); chmod($tmp . '/pdfs', 0777);

$cleanup = function () use (&$adminPdo, &$procs, $dbName, $dbUser, $tmp): void {
    foreach ($procs as $p) {
        @proc_terminate($p);
        @proc_close($p);
    }
    if ($adminPdo) {
        $adminPdo->exec("DROP DATABASE IF EXISTS `{$dbName}`");
        $adminPdo->exec("DROP USER IF EXISTS '{$dbUser}'@'%'");
    }
    exec('rm -rf ' . escapeshellarg($tmp));
};
register_shutdown_function($cleanup);

$adminPdo = new PDO(
    'mysql:host=' . (getenv('TEST_DB_HOST') ?: '127.0.0.1') . ';port=' . (getenv('TEST_DB_PORT') ?: '3306') . ';charset=utf8mb4',
    getenv('TEST_DB_ADMIN_USER') ?: 'root', getenv('TEST_DB_ADMIN_PASS') ?: '',
    [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION, PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC]
);
$adminPdo->exec("DROP DATABASE IF EXISTS `{$dbName}`");
$adminPdo->exec("CREATE DATABASE `{$dbName}` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci");
$adminPdo->exec("USE `{$dbName}`");
$schema = (string) file_get_contents(dirname($root) . '/database/schema.sql');
$schema = preg_replace('/^CREATE DATABASE.*?;\s*USE `varma_sharma_caters`;/ms', '', $schema);
$adminPdo->exec($schema);

// The limited account from docs/02_DATABASE_ARCHITECTURE.md (activity_logs append-only).
$adminPdo->exec("DROP USER IF EXISTS '{$dbUser}'@'%'");
$adminPdo->exec("CREATE USER '{$dbUser}'@'%' IDENTIFIED BY '{$dbPass}'");
foreach (['users', 'user_sessions', 'login_attempts', 'password_reset_requests', 'food_catalog', 'events', 'event_food_items', 'event_staff', 'event_pdfs'] as $t) {
    $adminPdo->exec("GRANT SELECT, INSERT, UPDATE, DELETE ON `{$dbName}`.`{$t}` TO '{$dbUser}'@'%'");
}
$adminPdo->exec("GRANT SELECT, INSERT ON `{$dbName}`.`activity_logs` TO '{$dbUser}'@'%'");
$adminPdo->exec("GRANT SELECT ON `{$dbName}`.`v_event_list` TO '{$dbUser}'@'%'");
$adminPdo->exec("GRANT SELECT ON `{$dbName}`.`schema_version` TO '{$dbUser}'@'%'");

$writeEnv = function (string $file, array $extra) use ($dbName, $dbUser, $dbPass, $tmp): void {
    $v = array_merge([
        'APP_ENV' => 'local', 'REQUIRE_HTTPS' => 'false', 'DB_HOST' => getenv('TEST_DB_HOST') ?: '127.0.0.1',
        'DB_PORT' => getenv('TEST_DB_PORT') ?: '3306', 'DB_NAME' => $dbName, 'DB_USER' => $dbUser, 'DB_PASS' => $dbPass,
        'STORAGE_PATH' => $tmp . '/pdfs', 'PDF_MAX_BYTES' => '1048576', 'LOGIN_IP_MAX_FAILURES' => '500',
        'LOGIN_MAX_FAILURES' => '5', 'LOGIN_ACCOUNT_MAX_FAILURES' => '20',
    ], $extra);
    file_put_contents($file, implode("\n", array_map(fn ($k, $x) => "{$k}={$x}", array_keys($v), $v)) . "\n");
};
$envFile = getenv('TEST_ENV_PATH') ?: $tmp . '/main.env';
$writeEnv($envFile, []);

$startServer = function (int $port, string $env) use ($root, &$procs): void {
    $cmd = [PHP_BINARY, '-d', 'upload_max_filesize=6M', '-d', 'post_max_size=7M', '-S', "127.0.0.1:{$port}", '-t', "{$root}/public", "{$root}/public/index.php"];
    $p = proc_open($cmd, [1 => ['file', '/dev/null', 'w'], 2 => ['file', sys_get_temp_dir() . "/vs_server_{$port}.log", 'w']], $pipes, $root,
        array_merge(getenv(), ['VS_ENV_FILE' => $env, 'PHP_CLI_SERVER_WORKERS' => '8']));
    $procs[] = $p;
    for ($i = 0; $i < 50; $i++) {
        if (@fsockopen('127.0.0.1', $port)) {
            return;
        }
        usleep(100000);
    }
    fwrite(STDERR, "server did not start\n");
    exit(2);
};
if ($ownServer) {
    $port = random_int(20000, 40000);
    $startServer($port, $envFile);
    $base = "http://127.0.0.1:{$port}";
} else {
    $base = rtrim((string) getenv('TEST_BASE_URL'), '/');
}
$GLOBALS['api_base'] = $base;

// First administrator through the real CLI tool.
$adminPass = pw();
$runTool = function (string $tool, array $args, string $password) use ($root, $envFile): array {
    $cmd = PHP_BINARY . " {$root}/tools/{$tool} " . implode(' ', array_map('escapeshellarg', $args)) . ' 2>&1';
    exec("VS_ENV_FILE=" . escapeshellarg($envFile) . ' ADMIN_PASSWORD=' . escapeshellarg($password) . " {$cmd}", $out, $rc);
    return [$rc, implode("\n", $out)];
};

// ================================================================= TESTS
section('Configuration');
$probe = fn (string $file, string $code) => trim((string) shell_exec('VS_ENV_FILE=' . escapeshellarg($file) . ' ' . escapeshellarg(PHP_BINARY) . ' -r ' . escapeshellarg("require '{$root}/src/autoload.php'; use VS\\Config\\Config; {$code}") . ' 2>&1'));
check('.env.example parses: trailing comments are ignored', $probe($root . '/.env.example', 'echo Config::get("APP_TIMEZONE"), "|", Config::int("SESSION_TTL_HOURS", 1), "|", var_export(Config::bool("APP_DEBUG", true), true), "|", Config::get("DB_USER");') === 'Asia/Kolkata|168|false|vs_api');
file_put_contents($tmp . '/q.env', "A=\"pa ss#word\"\nB='x y'\n# comment\nC=plain # note\nD=\n");
check('quoted values keep # and spaces; empty values fall back to defaults', $probe($tmp . '/q.env', 'echo Config::get("A"), "|", Config::get("B"), "|", Config::get("C"), "|", Config::get("D", "dflt");') === 'pa ss#word|x y|plain|dflt');

section('Setup: tools');
[$rc, $out] = $runTool('create_admin.php', ['--username=owner', '--full-name=Test Owner', '--phone=9876500000'], $adminPass);
check('create_admin.php creates the first administrator', $rc === 0 && str_contains($out, 'created'), $out);
[$rc, $out] = $runTool('create_admin.php', ['--username=owner', '--full-name=Dup'], $adminPass);
check('create_admin.php refuses a duplicate username', $rc === 1, $out);
[$rc, $out] = $runTool('create_admin.php', ['--username=weak1', '--full-name=Weak'], 'short');
check('create_admin.php rejects a weak password', $rc === 1, $out);
$hash = $adminPdo->query("SELECT password_hash FROM users WHERE username='owner'")->fetchColumn();
check('password stored as bcrypt/argon hash, never plain text', str_starts_with($hash, '$2y$') && $hash !== $adminPass && !str_contains($hash, $adminPass));
check('no users exist besides the ones the tests created', (int) $adminPdo->query('SELECT COUNT(*) FROM users')->fetchColumn() === 1);

section('Authentication');
$r = login('owner', $adminPass);
$adminTok = d($r)['token'] ?? '';
check('valid login returns 200 and a 64-hex token', $r['status'] === 200 && preg_match('/^[a-f0-9]{64}$/', $adminTok) === 1, brief($r));
check('login response never contains a password hash', !str_contains($r['raw'], 'password_hash') && !str_contains($r['raw'], '$2y$'));
check('login returns the user profile with role admin', d($r)['user']['role'] === 'admin' && d($r)['user']['username'] === 'owner');
$row = $adminPdo->query('SELECT token_hash FROM user_sessions ORDER BY id DESC LIMIT 1')->fetch();
check('database stores only SHA-256 of the token', $row['token_hash'] === hash('sha256', $adminTok) && $row['token_hash'] !== $adminTok);
check('the raw token is not stored anywhere in user_sessions', (int) $adminPdo->query("SELECT COUNT(*) FROM user_sessions WHERE token_hash = '{$adminTok}'")->fetchColumn() === 0);
check('responses carry security headers', ($r['headers']['x-content-type-options'] ?? '') === 'nosniff' && str_contains($r['headers']['cache-control'] ?? '', 'no-store'));

$bad = login('owner', 'WrongPass123');
$unknown = login('nobody_here', 'WrongPass123');
check('wrong password -> 401 INVALID_CREDENTIALS', $bad['status'] === 401 && code($bad) === 'INVALID_CREDENTIALS');
check('unknown user gives the identical error (no user enumeration)', $unknown['status'] === 401 && $unknown['json']['error'] === $bad['json']['error']);
check('empty credentials -> 422', login('', '')['status'] === 422);
check('non-JSON login body -> 415', api('POST', '/api/auth/login', null, null, ['raw_body' => 'username=owner', 'content_type' => 'application/x-www-form-urlencoded'])['status'] === 415);
check('malformed JSON -> 400', api('POST', '/api/auth/login', null, null, ['raw_body' => '{bad'])['status'] === 400);
check('array instead of password string -> rejected, no crash', api('POST', '/api/auth/login', ['username' => 'owner', 'password' => ['x']])['status'] === 422);

// users for the rest of the run
$staffPass = pw();
$mk = api('POST', '/api/users', ['username' => 'staff1', 'full_name' => 'Staff One', 'password' => $staffPass, 'role' => 'staff', 'phone' => '9876511111'], $adminTok);
check('admin creates a staff user -> 201 with must_change_password', $mk['status'] === 201 && d($mk)['must_change_password'] === true && d($mk)['role'] === 'staff', brief($mk));
$staff1Id = (int) d($mk)['id'];
$staff2Pass = pw();
$staff2Id = (int) d(api('POST', '/api/users', ['username' => 'staff2', 'full_name' => 'Staff Two', 'password' => $staff2Pass], $adminTok))['id'];

$me = api('GET', '/api/auth/me', null, $adminTok);
check('GET /auth/me with valid session -> 200', $me['status'] === 200 && d($me)['user']['username'] === 'owner');
check('/auth/me without token -> 401', api('GET', '/api/auth/me')['status'] === 401);
check('/auth/me with random token -> 401', api('GET', '/api/auth/me', null, bin2hex(random_bytes(32)))['status'] === 401);
check('/auth/me with malformed token -> 401', api('GET', '/api/auth/me', null, 'abc')['status'] === 401);

// staff must change the admin-issued password first
$st = tokenOf('staff1', $staffPass);
$blocked = api('GET', '/api/events', null, $st);
check('temporary password: protected endpoints blocked with PASSWORD_CHANGE_REQUIRED', $blocked['status'] === 403 && code($blocked) === 'PASSWORD_CHANGE_REQUIRED');
check('temporary password: /auth/me still allowed', api('GET', '/api/auth/me', null, $st)['status'] === 200);
$newStaffPass = pw();
check('change-password rejects wrong current password', api('POST', '/api/auth/change-password', ['current_password' => 'nope12345', 'new_password' => $newStaffPass], $st)['status'] === 422);
check('change-password rejects weak new password', api('POST', '/api/auth/change-password', ['current_password' => $staffPass, 'new_password' => 'abcdefgh'], $st)['status'] === 422);
check('change-password rejects same password', api('POST', '/api/auth/change-password', ['current_password' => $staffPass, 'new_password' => $staffPass], $st)['status'] === 422);
$st2 = tokenOf('staff1', $staffPass); // a second device
$cp = api('POST', '/api/auth/change-password', ['current_password' => $staffPass, 'new_password' => $newStaffPass], $st);
check('change-password succeeds -> 200', $cp['status'] === 200, brief($cp));
check('old password no longer works', login('staff1', $staffPass)['status'] === 401);
check('new password works', login('staff1', $newStaffPass)['status'] === 200);
check('other devices are signed out after a password change', api('GET', '/api/auth/me', null, $st2)['status'] === 401);
check('current device stays signed in', api('GET', '/api/auth/me', null, $st)['status'] === 200);
$staffPass = $newStaffPass;
$st = tokenOf('staff1', $staffPass);
check('after changing it the temporary-password lock is gone', api('GET', '/api/events', null, $st)['status'] === 200);

$tk = tokenOf('staff2', $staff2Pass);
check('logout -> 200', api('POST', '/api/auth/logout', null, $tk)['status'] === 200);
check('token is rejected after logout', api('GET', '/api/auth/me', null, $tk)['status'] === 401);
check('session row marked revoked in the database', (int) $adminPdo->query("SELECT COUNT(*) FROM user_sessions WHERE revoked_at IS NOT NULL")->fetchColumn() >= 1);

// staff2 finishes onboarding
$tk = tokenOf('staff2', $staff2Pass);
$staff2Pass2 = pw();
api('POST', '/api/auth/change-password', ['current_password' => $staff2Pass, 'new_password' => $staff2Pass2], $tk);
$staff2Pass = $staff2Pass2;
$st2 = tokenOf('staff2', $staff2Pass);

$adminPdo->exec("UPDATE user_sessions SET expires_at = UTC_TIMESTAMP() - INTERVAL 1 MINUTE WHERE token_hash = '" . hash('sha256', $st2) . "'");
check('expired session -> 401', api('GET', '/api/auth/me', null, $st2)['status'] === 401);
$st2 = tokenOf('staff2', $staff2Pass);
$adminPdo->exec("UPDATE user_sessions SET last_used_at = UTC_TIMESTAMP() - INTERVAL 100 HOUR WHERE token_hash = '" . hash('sha256', $st2) . "'");
check('idle session (unused for 100h) -> 401', api('GET', '/api/auth/me', null, $st2)['status'] === 401);
$st2 = tokenOf('staff2', $staff2Pass);

section('Inactive users and user management');
$tmpPass = pw();
$ux = api('POST', '/api/users', ['username' => 'inactive1', 'full_name' => 'Inactive User', 'password' => $tmpPass], $adminTok);
$uxId = (int) d($ux)['id'];
$uxTok = tokenOf('inactive1', $tmpPass);
$deact = api('PATCH', "/api/users/{$uxId}/status", ['is_active' => false], $adminTok);
check('admin deactivates a user -> 200', $deact['status'] === 200 && d($deact)['is_active'] === false, brief($deact));
$li = login('inactive1', $tmpPass);
check('inactive user with correct password -> 403 ACCOUNT_INACTIVE', $li['status'] === 403 && code($li) === 'ACCOUNT_INACTIVE');
check('inactive user with wrong password -> 401 (status not leaked)', login('inactive1', 'WrongPass123')['status'] === 401);
check('existing session of a deactivated user stops working at once', api('GET', '/api/auth/me', null, $uxTok)['status'] === 401);
$react = api('PATCH', "/api/users/{$uxId}/status", ['is_active' => true], $adminTok);
check('admin re-activates the user', $react['status'] === 200 && login('inactive1', $tmpPass)['status'] === 200);

check('duplicate username -> 409', api('POST', '/api/users', ['username' => 'STAFF1', 'full_name' => 'X', 'password' => pw()], $adminTok)['status'] === 409);
check('invalid username -> 422', api('POST', '/api/users', ['username' => 'bad name', 'full_name' => 'X', 'password' => pw()], $adminTok)['status'] === 422);
check('weak password on create -> 422', api('POST', '/api/users', ['username' => 'weakpw', 'full_name' => 'X', 'password' => 'short'], $adminTok)['status'] === 422);
check('invalid role -> 422', api('POST', '/api/users', ['username' => 'badrole', 'full_name' => 'X', 'password' => pw(), 'role' => 'root'], $adminTok)['status'] === 422);
$list = api('GET', '/api/users', null, $adminTok);
check('admin lists users (no hashes leaked)', $list['status'] === 200 && count(d($list)['users']) === 4 && !str_contains($list['raw'], 'password_hash') && !str_contains($list['raw'], '$2y$'));
$upd = api('PUT', "/api/users/{$staff2Id}", ['full_name' => 'Staff Two Renamed', 'phone' => '9876522222'], $adminTok);
check('admin updates a user', $upd['status'] === 200 && d($upd)['full_name'] === 'Staff Two Renamed');
$role = api('PATCH', "/api/users/{$staff2Id}/role", ['role' => 'admin'], $adminTok);
check('admin changes a role to admin', $role['status'] === 200 && d($role)['role'] === 'admin');
check('role change takes effect on the existing session at once', api('GET', '/api/users', null, $st2)['status'] === 200);
check('admin changes it back to staff', api('PATCH', "/api/users/{$staff2Id}/role", ['role' => 'staff'], $adminTok)['status'] === 200);
check('role change back takes effect at once', api('GET', '/api/users', null, $st2)['status'] === 403);
$ownId = (int) $adminPdo->query("SELECT id FROM users WHERE username='owner'")->fetchColumn();
check('admin cannot deactivate themselves', api('PATCH', "/api/users/{$ownId}/status", ['is_active' => false], $adminTok)['status'] === 409);
check('admin cannot remove their own admin role', api('PATCH', "/api/users/{$ownId}/role", ['role' => 'staff'], $adminTok)['status'] === 409);
check('unknown user -> 404', api('GET', '/api/users/999999', null, $adminTok)['status'] === 404);
check('empty update -> 422', api('PUT', "/api/users/{$staff2Id}", [], $adminTok)['status'] === 422);

section('Forgot password (administrator-managed)');
$fp1 = api('POST', '/api/auth/forgot-password', ['username' => 'staff2']);
$fp2 = api('POST', '/api/auth/forgot-password', ['username' => 'does_not_exist']);
check('forgot-password gives the same 202 answer for known and unknown users', $fp1['status'] === 202 && $fp2['status'] === 202 && $fp1['json'] === $fp2['json']);
api('POST', '/api/auth/forgot-password', ['username' => 'staff2']);
check('repeat requests create only one pending request', (int) $adminPdo->query("SELECT COUNT(*) FROM password_reset_requests WHERE user_id={$staff2Id} AND status='pending'")->fetchColumn() === 1);
check('unknown user creates no request row', (int) $adminPdo->query('SELECT COUNT(*) FROM password_reset_requests')->fetchColumn() === 1);
check('staff cannot see reset requests', api('GET', '/api/password-reset-requests', null, $st2)['status'] === 403);
$reqs = api('GET', '/api/password-reset-requests', null, $adminTok);
$reqId = (int) (d($reqs)['requests'][0]['id'] ?? 0);
check('admin sees the pending request', $reqs['status'] === 200 && d($reqs)['requests'][0]['username'] === 'staff2');
check('temporary password must satisfy the policy', api('POST', "/api/password-reset-requests/{$reqId}/complete", ['temporary_password' => 'weak'], $adminTok)['status'] === 422);
$temp = pw();
$done = api('POST', "/api/password-reset-requests/{$reqId}/complete", ['temporary_password' => $temp], $adminTok);
check('admin completes the request with a temporary password', $done['status'] === 200 && d($done)['status'] === 'completed', brief($done));
check('request cannot be handled twice', api('POST', "/api/password-reset-requests/{$reqId}/complete", ['temporary_password' => pw()], $adminTok)['status'] === 409);
check('user sessions were signed out by the reset', api('GET', '/api/auth/me', null, $st2)['status'] === 401);
check('old password is dead, temporary password works', login('staff2', $staff2Pass)['status'] === 401 && login('staff2', $temp)['status'] === 200);
$tt = tokenOf('staff2', $temp);
check('user is forced to change the temporary password', code(api('GET', '/api/events', null, $tt)) === 'PASSWORD_CHANGE_REQUIRED');
$staff2Pass = pw();
api('POST', '/api/auth/change-password', ['current_password' => $temp, 'new_password' => $staff2Pass], $tt);
$st2 = tokenOf('staff2', $staff2Pass);
api('POST', '/api/auth/forgot-password', ['username' => 'staff2']);
$reqId2 = (int) $adminPdo->query("SELECT id FROM password_reset_requests WHERE status='pending'")->fetchColumn();
check('admin can reject a request', d(api('POST', "/api/password-reset-requests/{$reqId2}/reject", null, $adminTok))['status'] === 'rejected');
$direct = api('POST', "/api/users/{$staff2Id}/reset-password", ['temporary_password' => $tmp2 = pw()], $adminTok);
check('admin can reset a password directly', $direct['status'] === 200);
check('admin cannot reset their own password through the admin route', api('POST', "/api/users/{$ownId}/reset-password", ['temporary_password' => pw()], $adminTok)['status'] === 409);
$staff2Pass = pw();
$tt = tokenOf('staff2', $tmp2);
api('POST', '/api/auth/change-password', ['current_password' => $tmp2, 'new_password' => $staff2Pass], $tt);
$st2 = tokenOf('staff2', $staff2Pass);

section('Login rate limiting');
api('POST', '/api/users', ['username' => 'locky', 'full_name' => 'Lock Test', 'password' => $lp = pw()], $adminTok);
$codes = [];
for ($i = 0; $i < 6; $i++) {
    $codes[] = login('locky', 'WrongPass123')['status'];
}
check('5 wrong passwords -> 401, the 6th is blocked with 429', $codes === [401, 401, 401, 401, 401, 429], implode(',', $codes));
$blocked = login('locky', $lp);
check('even the correct password is refused while blocked', $blocked['status'] === 429 && ($blocked['headers']['retry-after'] ?? '') !== '');
$codes = [];
for ($i = 0; $i < 6; $i++) {
    $codes[] = login('no_such_account', 'WrongPass123')['status'];
}
check('unknown usernames are rate limited the same way', $codes === [401, 401, 401, 401, 401, 429], implode(',', $codes));
check('failed attempts are recorded', (int) $adminPdo->query("SELECT COUNT(*) FROM login_attempts WHERE username='locky'")->fetchColumn() === 5);
check('other accounts are not affected', login('owner', $adminPass)['status'] === 200);
$par = parallel(array_fill(0, 12, ['POST', '/api/auth/login', ['username' => 'racer', 'password' => 'WrongPass123'], null, []]));
$n401 = count(array_filter($par, fn ($x) => $x['status'] === 401));
check('12 parallel guesses: no more than 5 are let through', $n401 <= 5 && count(array_filter($par, fn ($x) => $x['status'] === 429)) >= 7, "401s={$n401}");
$adminPdo->exec("DELETE FROM login_attempts WHERE username IN ('locky','racer','no_such_account')");
$fp = [];
for ($i = 0; $i < 7; $i++) {
    $fp[] = api('POST', '/api/auth/forgot-password', ['username' => 'staff1'])['status'];
}
check('forgot-password is rate limited per IP (5/hour)', array_slice($fp, 5) === [429, 429], implode(',', $fp));

// second server with a tiny IP limit and one that insists on HTTPS
$ipEnv = $tmp . '/ip.env';
$writeEnv($ipEnv, ['LOGIN_IP_MAX_FAILURES' => '3', 'LOGIN_MAX_FAILURES' => '50', 'LOGIN_ACCOUNT_MAX_FAILURES' => '500']);
$httpsEnv = $tmp . '/https.env';
$writeEnv($httpsEnv, ['REQUIRE_HTTPS' => 'true']);
if ($ownServer) {
    $p2 = random_int(41000, 45000);
    $p3 = random_int(46000, 50000);
    $startServer($p2, $ipEnv);
    $startServer($p3, $httpsEnv);
    $GLOBALS['api_base'] = "http://127.0.0.1:{$p2}";
    $adminPdo->exec('DELETE FROM login_attempts');
    $c = [];
    for ($i = 0; $i < 5; $i++) {
        $c[] = login('u' . $i, 'WrongPass123')['status'];
    }
    check('per-IP limit blocks a client that tries many different usernames', $c === [401, 401, 401, 429, 429], implode(',', $c));
    $GLOBALS['api_base'] = "http://127.0.0.1:{$p3}";
    check('REQUIRE_HTTPS=true rejects plain HTTP', api('GET', '/api/auth/me')['status'] === 403);
    $GLOBALS['api_base'] = $base;
    $adminPdo->exec("DELETE FROM login_attempts");
}

// ------------------------------------------------------------------ Permissions
section('Authorization: admin vs staff');
$guard = [
    ['GET', '/api/users'], ['POST', '/api/users'], ['GET', "/api/users/{$staff1Id}"], ['PUT', "/api/users/{$staff1Id}"],
    ['PATCH', "/api/users/{$staff1Id}/status"], ['PATCH', "/api/users/{$staff1Id}/role"], ['POST', "/api/users/{$staff1Id}/reset-password"],
    ['GET', '/api/password-reset-requests'], ['POST', '/api/password-reset-requests/1/complete'], ['POST', '/api/password-reset-requests/1/reject'],
    ['GET', '/api/activity-logs'], ['POST', '/api/food-catalog'], ['PUT', '/api/food-catalog/1'], ['PATCH', '/api/food-catalog/1/status'], ['DELETE', '/api/events/1'],
];
$allForbidden = true;
foreach ($guard as [$m, $p]) {
    $x = api($m, $p, $m === 'GET' || $m === 'DELETE' ? null : ['x' => 1], $st);
    if ($x['status'] !== 403) {
        $allForbidden = false;
        echo "        staff got {$x['status']} on {$m} {$p}\n";
    }
}
check('staff gets 403 on all ' . count($guard) . ' administrator-only endpoints', $allForbidden);
$unauth = true;
foreach (array_merge($guard, [['GET', '/api/events'], ['POST', '/api/events'], ['GET', '/api/events/1'], ['PUT', '/api/events/1'], ['GET', '/api/history/daily'],
    ['GET', '/api/history/weekly'], ['GET', '/api/history/monthly'], ['GET', '/api/food-catalog'], ['POST', '/api/events/1/pdfs'], ['GET', '/api/events/1/pdfs'],
    ['GET', '/api/events/1/pdfs/current'], ['GET', '/api/events/1/pdfs/1/download'], ['GET', '/api/events/1/pdfs/1/verify'], ['GET', '/api/auth/me'],
    ['POST', '/api/auth/logout'], ['POST', '/api/auth/change-password']]) as [$m, $p]) {
    $x = api($m, $p, $m === 'GET' || $m === 'DELETE' ? null : ['x' => 1]);
    if ($x['status'] !== 401) {
        $unauth = false;
        echo "        anonymous got {$x['status']} on {$m} {$p}\n";
    }
}
check('every protected endpoint returns 401 without a token', $unauth);
check('unknown endpoint -> 404 JSON', ($x = api('GET', '/api/nothing'))['status'] === 404 && code($x) === 'NOT_FOUND');
$x = api('DELETE', '/api/auth/login');
check('wrong method -> 405 with Allow header', $x['status'] === 405 && ($x['headers']['allow'] ?? '') === 'POST');
check('a staff token cannot be replaced by a header trick (X-User-Role ignored)', api('GET', '/api/users', null, $st, ['headers' => ['X-User-Role: admin']])['status'] === 403);

// ------------------------------------------------------------------ Food catalogue
section('Food catalogue');
$c1 = api('POST', '/api/food-catalog', ['name' => 'இட்லி', 'default_unit' => 'pcs'], $adminTok);
check('admin adds a Tamil food item -> 201', $c1['status'] === 201 && d($c1)['name'] === 'இட்லி', brief($c1));
$catId = (int) d($c1)['id'];
$c2 = api('POST', '/api/food-catalog', ['name' => 'Aavin Milk', 'default_unit' => 'litre'], $adminTok);
$cat2 = (int) d($c2)['id'];
check('duplicate name (case-insensitive) -> 409', api('POST', '/api/food-catalog', ['name' => 'aavin milk'], $adminTok)['status'] === 409);
check('blank name -> 422', api('POST', '/api/food-catalog', ['name' => '   '], $adminTok)['status'] === 422);
$e = api('PUT', "/api/food-catalog/{$cat2}", ['name' => 'Aavin Milk (Full cream)'], $adminTok);
check('admin edits an item and unit is kept when omitted', $e['status'] === 200 && d($e)['name'] === 'Aavin Milk (Full cream)' && d($e)['default_unit'] === 'litre');
check('editing an unknown item -> 404', api('PUT', '/api/food-catalog/99999', ['name' => 'X'], $adminTok)['status'] === 404);
$sl = api('GET', '/api/food-catalog', null, $st);
check('staff can read the catalogue', $sl['status'] === 200 && count(d($sl)['items']) === 2);
$off = api('PATCH', "/api/food-catalog/{$cat2}/status", ['is_active' => false], $adminTok);
check('admin deactivates an item', $off['status'] === 200 && d($off)['is_active'] === false);
check('staff no longer see the inactive item', count(d(api('GET', '/api/food-catalog', null, $st))['items']) === 1);
check('staff cannot ask for inactive items', count(d(api('GET', '/api/food-catalog?include_inactive=1', null, $st))['items']) === 1);
check('admin can list inactive items too', count(d(api('GET', '/api/food-catalog?include_inactive=1', null, $adminTok))['items']) === 2);
check('catalogue search', count(d(api('GET', '/api/food-catalog?search=' . rawurlencode('இட்'), null, $st))['items']) === 1);
check('is_active must be a boolean', api('PATCH', "/api/food-catalog/{$cat2}/status", ['is_active' => 'yes'], $adminTok)['status'] === 422);

// ------------------------------------------------------------------ Events
section('Events: create and read');
function ev(array $over = []): array
{
    return $over + [
        'customer_name' => 'ராமசாமி', 'customer_phone' => '98765 43210', 'event_location' => 'கோயம்புத்தூர், ராம் நகர்',
        'event_date' => '2026-12-28', 'event_time' => '09:30', 'notes' => 'முதல் மாடி',
        'food_items' => [
            ['row_no' => 1, 'item_name' => 'இட்லி', 'quantity' => '200 pcs', 'notes' => 'சூடாக', 'catalog_item_id' => $GLOBALS['catId']],
            ['row_no' => 2, 'item_name' => 'Sambar', 'quantity' => '30 L'],
        ],
        'staff' => [
            ['staff_type' => 'service_students', 'name_or_count' => '12', 'contact_number' => '9876500001'],
            ['staff_type' => 'cleaning', 'name_or_count' => 'Kumar', 'contact_number' => '9123456780'],
        ],
    ];
}
$GLOBALS['catId'] = $catId;
$cr = api('POST', '/api/events', ev(), $st);
$E = d($cr);
check('staff creates an event -> 201', $cr['status'] === 201, brief($cr));
check('event_code looks like VS-YYYY-NNNNNN and a UUID is assigned', preg_match('/^VS-\d{4}-\d{6}$/', $E['event_code']) === 1 && preg_match('/^[0-9a-f-]{36}$/', $E['event_uid']) === 1);
check('phone is normalised (spaces removed)', $E['customer_phone'] === '9876543210');
check('created_by is the signed-in user, row_version starts at 1', $E['created_by'] === $staff1Id && $E['row_version'] === 1 && $E['updated_by'] === null);
check('created/updated timestamps are returned in UTC', str_ends_with($E['created_at'], 'Z') && str_ends_with($E['updated_at'], 'Z'));
check('Tamil text round-trips intact', $E['customer_name'] === 'ராமசாமி' && $E['food_items'][0]['item_name'] === 'இட்லி' && $E['food_items'][0]['notes'] === 'சூடாக');
check('food rows saved with quantity and notes', count($E['food_items']) === 2 && $E['food_items'][0]['quantity'] === '200 pcs');
check('staff block saved', count($E['staff']) === 2);
$eid = $E['id'];
$dbRow = $adminPdo->query("SELECT * FROM events WHERE id={$eid}")->fetch();
check('event row really is in MySQL with correct fields', $dbRow['customer_name'] === 'ராமசாமி' && $dbRow['event_date'] === '2026-12-28' && $dbRow['event_time'] === '09:30:00');
check('food rows in MySQL', (int) $adminPdo->query("SELECT COUNT(*) FROM event_food_items WHERE event_id={$eid}")->fetchColumn() === 2);
check('staff rows in MySQL', (int) $adminPdo->query("SELECT COUNT(*) FROM event_staff WHERE event_id={$eid} AND staff_type IN ('service_students','cleaning')")->fetchColumn() === 2);
$g = api('GET', "/api/events/{$eid}", null, $st2);
check('another staff member can view it by numeric id', $g['status'] === 200 && d($g)['event_code'] === $E['event_code']);
check('... and by event_uid', d(api('GET', '/api/events/' . $E['event_uid'], null, $st))['id'] === $eid);
check('GET shows creator name', d($g)['created_by_name'] === 'Staff One');
check('unknown event -> 404', api('GET', '/api/events/999999', null, $st)['status'] === 404);
check('unknown uid -> 404', api('GET', '/api/events/00000000-0000-0000-0000-000000000000', null, $st)['status'] === 404);
$e2 = api('POST', '/api/events', ev(), $st);
check('every event gets its own unique code and uid', d($e2)['event_code'] !== $E['event_code'] && d($e2)['event_uid'] !== $E['event_uid']);

$uid = '3f2b8c1e-5d4a-4b7e-9a10-1c2d3e4f5a6b';
$i1 = api('POST', '/api/events', ev(['event_uid' => $uid]), $st);
$i2 = api('POST', '/api/events', ev(['event_uid' => $uid]), $st);
check('client-supplied event_uid works once; a retry gets 409 EVENT_EXISTS (no duplicate)', $i1['status'] === 201 && $i2['status'] === 409 && code($i2) === 'EVENT_EXISTS');
check('bad event_uid -> 422', api('POST', '/api/events', ev(['event_uid' => 'nope']), $st)['status'] === 422);

section('Events: validation');
$base20 = fn (int $n) => array_map(fn ($i) => ['row_no' => $i, 'item_name' => "Item {$i}", 'quantity' => '1 kg'], range(1, $n));
$r20 = api('POST', '/api/events', ev(['food_items' => $base20(20)]), $st);
check('exactly 20 food rows accepted and stored', $r20['status'] === 201 && count(d($r20)['food_items']) === 20 && (int) $adminPdo->query('SELECT COUNT(*) FROM event_food_items WHERE event_id=' . d($r20)['id'])->fetchColumn() === 20);
$r21 = api('POST', '/api/events', ev(['food_items' => $base20(21)]), $st);
check('21 food rows rejected -> 422', $r21['status'] === 422 && isset($r21['json']['error']['fields']['food_items']));
$cnt = (int) $adminPdo->query('SELECT COUNT(*) FROM events')->fetchColumn();
check('rejected events leave nothing in the database', $cnt === 4, "events in db: {$cnt}");
check('row_no 21 rejected', api('POST', '/api/events', ev(['food_items' => [['row_no' => 21, 'item_name' => 'X']]]), $st)['status'] === 422);
check('row_no 0 rejected', api('POST', '/api/events', ev(['food_items' => [['row_no' => 0, 'item_name' => 'X']]]), $st)['status'] === 422);
check('duplicate row_no rejected', api('POST', '/api/events', ev(['food_items' => [['row_no' => 3, 'item_name' => 'A'], ['row_no' => 3, 'item_name' => 'B']]]), $st)['status'] === 422);
check('quantity without an item name rejected', api('POST', '/api/events', ev(['food_items' => [['row_no' => 1, 'quantity' => '5 kg']]]), $st)['status'] === 422);
$blank = api('POST', '/api/events', ev(['food_items' => [['item_name' => ''], ['row_no' => 5, 'item_name' => 'Rice', 'quantity' => '10 kg'], []]]), $st);
check('completely blank form rows are skipped, row_no kept', $blank['status'] === 201 && count(d($blank)['food_items']) === 1 && d($blank)['food_items'][0]['row_no'] === 5, brief($blank));
check('row numbers default to the position when omitted', array_column(d(api('POST', '/api/events', ev(['food_items' => [['item_name' => 'A'], ['item_name' => 'B']]]), $st))['food_items'], 'row_no') === [1, 2]);
check('unknown catalogue item rejected', api('POST', '/api/events', ev(['food_items' => [['item_name' => 'A', 'catalog_item_id' => 999999]]]), $st)['status'] === 422);
check('food_items must be a list', api('POST', '/api/events', ev(['food_items' => 'rice']), $st)['status'] === 422);
foreach (['service_students', 'cleaning'] as $t) {
    $ok[$t] = api('POST', '/api/events', ev(['staff' => [['staff_type' => $t, 'name_or_count' => '3']]]), $st)['status'] === 201;
}
check('both staff categories accepted', !in_array(false, $ok, true));
foreach (['persons', 'ladies', 'management', 'driver', 'chef'] as $t) {
    check("retired or unknown staff category rejected: {$t}", api('POST', '/api/events', ev(['staff' => [['staff_type' => $t, 'name_or_count' => '1']]]), $st)['status'] === 422);
}
check('numeric ENUM index as staff type rejected', api('POST', '/api/events', ev(['staff' => [['staff_type' => 1, 'name_or_count' => '1']]]), $st)['status'] === 422);
check('the same staff category twice rejected', api('POST', '/api/events', ev(['staff' => [['staff_type' => 'cleaning', 'name_or_count' => 'A'], ['staff_type' => 'cleaning', 'name_or_count' => 'B']]]), $st)['status'] === 422);
check('more than two staff entries rejected', api('POST', '/api/events', ev(['staff' => array_fill(0, 3, ['staff_type' => 'cleaning', 'name_or_count' => 'A'])]), $st)['status'] === 422);
check('bad staff contact number rejected', api('POST', '/api/events', ev(['staff' => [['staff_type' => 'cleaning', 'contact_number' => 'abc']]]), $st)['status'] === 422);
$bad = [
    'missing customer_name' => ['customer_name' => null], 'blank customer_name' => ['customer_name' => '   '],
    'phone with letters' => ['customer_phone' => '98765abcde'], 'phone too short' => ['customer_phone' => '12345'],
    'missing location' => ['event_location' => ''], 'impossible date 2026-02-30' => ['event_date' => '2026-02-30'],
    'wrong date format' => ['event_date' => '28-12-2026'], 'time 25:00' => ['event_time' => '25:00'], 'time not a string' => ['event_time' => 930],
    'name as array' => ['customer_name' => ['x']], 'name too long' => ['customer_name' => str_repeat('அ', 121)],
];
foreach ($bad as $label => $over) {
    $x = api('POST', '/api/events', ev($over), $st);
    check("invalid input rejected: {$label}", $x['status'] === 422 && ($x['json']['error']['code'] ?? '') === 'VALIDATION_FAILED', brief($x));
}
$all = api('POST', '/api/events', ['customer_name' => '', 'customer_phone' => 'x'], $st);
check('all field errors are reported together', count($all['json']['error']['fields'] ?? []) >= 4);
check('empty body -> 400/422, never 500', in_array(api('POST', '/api/events', [], $st)['status'], [400, 422], true));

section('Events: edit and version conflicts');
$up = ev(['customer_name' => 'முருகன்', 'event_time' => '18:00', 'row_version' => 1,
    'food_items' => [['row_no' => 4, 'item_name' => 'Pongal', 'quantity' => '20 kg']], 'staff' => [['staff_type' => 'cleaning', 'name_or_count' => '4']]]);
$put = api('PUT', "/api/events/{$eid}", $up, $st);
check('owner edits the event -> 200', $put['status'] === 200, brief($put));
check('row_version incremented and updated_by set', d($put)['row_version'] === 2 && d($put)['updated_by'] === $staff1Id && d($put)['updated_by_name'] === 'Staff One');
check('food and staff were replaced', count(d($put)['food_items']) === 1 && d($put)['food_items'][0]['item_name'] === 'Pongal' && count(d($put)['staff']) === 1 && d($put)['staff'][0]['staff_type'] === 'cleaning');
check('edit persisted in MySQL', $adminPdo->query("SELECT customer_name FROM events WHERE id={$eid}")->fetchColumn() === 'முருகன்' && (int) $adminPdo->query("SELECT COUNT(*) FROM event_food_items WHERE event_id={$eid}")->fetchColumn() === 1);
check('created_by is unchanged by an edit', d($put)['created_by'] === $staff1Id);
$stale = api('PUT', "/api/events/{$eid}", $up, $st);
check('editing from a stale copy -> 409 VERSION_CONFLICT with current version', $stale['status'] === 409 && code($stale) === 'VERSION_CONFLICT' && $stale['json']['error']['current_row_version'] === 2);
check('the stale edit changed nothing', $adminPdo->query("SELECT customer_name FROM events WHERE id={$eid}")->fetchColumn() === 'முருகன்');
check('PUT without row_version -> 422', api('PUT', "/api/events/{$eid}", array_diff_key(ev(['food_items' => [], 'staff' => []]), ['x' => 1]), $st)['status'] === 422);
$noFood = $up; $noFood['row_version'] = 2; unset($noFood['food_items']);
check('PUT without food_items is refused (cannot silently erase rows)', api('PUT', "/api/events/{$eid}", $noFood, $st)['status'] === 422);
check('PUT with invalid data leaves the event untouched', api('PUT', "/api/events/{$eid}", ['row_version' => 2, 'food_items' => $base20(21)] + $up, $st)['status'] === 422 && (int) $adminPdo->query("SELECT row_version FROM events WHERE id={$eid}")->fetchColumn() === 2);
$clear = api('PUT', "/api/events/{$eid}", ['row_version' => 2, 'food_items' => [], 'staff' => []] + $up, $st);
check('sending [] clears the tables deliberately', $clear['status'] === 200 && d($clear)['food_items'] === [] && d($clear)['staff'] === []);
check('staff cannot edit an event created by someone else -> 403', api('PUT', "/api/events/{$eid}", ['row_version' => 3] + $up, $st2)['status'] === 403);
$adm = api('PUT', "/api/events/{$eid}", ['row_version' => 3, 'customer_name' => 'Admin Edit'] + $up, $adminTok);
check('administrator can edit any event; updated_by is the admin', $adm['status'] === 200 && d($adm)['updated_by'] === $ownId && d($adm)['created_by'] === $staff1Id);
check('editing an unknown event -> 404', api('PUT', '/api/events/999999', ['row_version' => 1] + $up, $st)['status'] === 404);

$race = api('POST', '/api/events', ev(), $st);
$rid = d($race)['id'];
$res = parallel([
    ['PUT', "/api/events/{$rid}", ev(['customer_name' => 'Racer A', 'row_version' => 1, 'staff' => []]), $st, []],
    ['PUT', "/api/events/{$rid}", ev(['customer_name' => 'Racer B', 'row_version' => 1, 'staff' => []]), $st, []],
    ['PUT', "/api/events/{$rid}", ev(['customer_name' => 'Racer C', 'row_version' => 1, 'staff' => []]), $st, []],
]);
$codes = array_map(fn ($x) => $x['status'], $res);
sort($codes);
check('3 simultaneous edits of the same version: exactly one wins, two get 409', $codes === [200, 409, 409], implode(',', $codes));
check('row_version is 2 after the race', (int) $adminPdo->query("SELECT row_version FROM events WHERE id={$rid}")->fetchColumn() === 2);

section('Events: soft deletion');
$del = api('POST', '/api/events', ev(), $st);
$did = d($del)['id'];
check('staff cannot delete -> 403', api('DELETE', "/api/events/{$did}", null, $st)['status'] === 403);
check('event is still there after the refused delete', api('GET', "/api/events/{$did}", null, $st)['status'] === 200);
$dd = api('DELETE', "/api/events/{$did}", null, $adminTok);
check('admin deletes -> 200', $dd['status'] === 200 && d($dd)['deleted'] === true, brief($dd));
$row = $adminPdo->query("SELECT deleted_at, deleted_by FROM events WHERE id={$did}")->fetch();
check('soft delete: row stays in MySQL with deleted_at and deleted_by', $row !== false && $row['deleted_at'] !== null && (int) $row['deleted_by'] === $ownId);
check('children are kept for the audit trail', (int) $adminPdo->query("SELECT COUNT(*) FROM event_food_items WHERE event_id={$did}")->fetchColumn() === 2);
check('deleted event: GET -> 404', api('GET', "/api/events/{$did}", null, $adminTok)['status'] === 404);
check('deleted event: PUT -> 404', api('PUT', "/api/events/{$did}", ['row_version' => 1] + ev(['food_items' => [], 'staff' => []]), $adminTok)['status'] === 404);
check('deleted event: second DELETE -> 404', api('DELETE', "/api/events/{$did}", null, $adminTok)['status'] === 404);
check('deleted event: PDF upload -> 404', api('POST', "/api/events/{$did}/pdfs", null, $adminTok)['status'] === 404);
check('deleted event is absent from the list', !in_array($did, array_column(d(api('GET', '/api/events?per_page=100', null, $adminTok))['events'], 'id'), true));
check('the delete was written to the activity log', (int) $adminPdo->query("SELECT COUNT(*) FROM activity_logs WHERE action='event.delete' AND entity_id={$did}")->fetchColumn() === 1);

// ------------------------------------------------------------------ History
section('History: event_date based filtering');
$adminPdo->exec('DELETE FROM events'); // clean slate; children cascade
$mkEvent = function (string $name, string $date, string $time = '10:00', string $phone = '9000000001') use ($st) {
    $r = api('POST', '/api/events', ['customer_name' => $name, 'customer_phone' => $phone, 'event_location' => 'Hall', 'event_date' => $date, 'event_time' => $time], $st);
    if ($r['status'] !== 201) {
        fwrite(STDERR, 'history setup failed: ' . brief($r) . "\n");
        exit(2);
    }
    return d($r)['id'];
};
$mkEvent('Mon15', '2026-06-15', '08:00', '9000000015');
$mkEvent('Wed17a', '2026-06-17', '07:00', '9000000171');
$mkEvent('Wed17b', '2026-06-17', '19:30', '9000000172');
$mkEvent('Sun21', '2026-06-21', '12:00', '9000000021');
$mkEvent('Mon22', '2026-06-22', '09:00', '9000000022');
$mkEvent('Jul01', '2026-07-01', '09:00', '9000000701');
$mkEvent('Jun30', '2026-06-30', '23:30', '9000000630');
$mkEvent('Leap', '2028-02-29', '10:00', '9000002029');
$mkEvent('Future', '2030-01-01', '10:00', '9000002030');
$mkEvent('கோபாலன் Tamil', '2026-06-18', '11:00', '9444412345');
$mkEvent('100% Sure_Co', '2026-06-19', '11:00', '9000000100');
// all of the above were created "now" (Dec 2026) - created_at must never matter.
$day = api('GET', '/api/history/daily?date=2026-06-17', null, $st);
check('daily: returns exactly the events of the selected date', $day['status'] === 200 && array_column(d($day)['events'], 'customer_name') === ['Wed17b', 'Wed17a'], brief($day));
check('daily: period shows the date and count', d($day)['period'] === ['from' => '2026-06-17', 'to' => '2026-06-17', 'event_count' => 2]);
$today = gmdate('Y-m-d');
check('daily: events CREATED today are not listed for today (event_date used, not created_at)', d(api('GET', "/api/history/daily?date={$today}", null, $st))['events'] === []);
check('daily: a date with no events -> empty list, 200', d(api('GET', '/api/history/daily?date=2026-01-01', null, $st))['events'] === []);
$wk = api('GET', '/api/history/weekly?date=2026-06-18', null, $st); // Thursday
check('weekly: window is Monday 15 Jun to Sunday 21 Jun', d($wk)['period']['from'] === '2026-06-15' && d($wk)['period']['to'] === '2026-06-21');
check('weekly: includes Monday and Sunday, excludes the next Monday', array_column(d($wk)['events'], 'customer_name') === ['Sun21', '100% Sure_Co', 'கோபாலன் Tamil', 'Wed17b', 'Wed17a', 'Mon15'], implode(',', array_column(d($wk)['events'], 'customer_name')));
check('weekly: event count for the week is 6', d($wk)['period']['event_count'] === 6);
check('weekly: choosing a Sunday still gives that Monday-Sunday week', d(api('GET', '/api/history/weekly?date=2026-06-21', null, $st))['period']['from'] === '2026-06-15');
check('weekly: choosing a Monday starts the week on that day', d(api('GET', '/api/history/weekly?date=2026-06-22', null, $st))['period']['from'] === '2026-06-22');
check('weekly: this week (by creation date) holds none of these events', d(api('GET', "/api/history/weekly?date={$today}", null, $st))['events'] === []);
check('weekly: week crossing a month boundary (29 Jun-5 Jul) has 2 events', d(api('GET', '/api/history/weekly?date=2026-07-01', null, $st))['period']['event_count'] === 2);
$mo = api('GET', '/api/history/monthly?month=6&year=2026', null, $st);
check('monthly: June 2026 holds 8 events', d($mo)['period'] === ['from' => '2026-06-01', 'to' => '2026-06-30', 'event_count' => 8], json_encode(d($mo)['period']));
check('monthly: 30 Jun 23:30 is June, 1 Jul is July', in_array('Jun30', array_column(d($mo)['events'], 'customer_name'), true) && !in_array('Jul01', array_column(d($mo)['events'], 'customer_name'), true));
check('monthly: July 2026 holds Jul01 only', array_column(d(api('GET', '/api/history/monthly?month=7&year=2026', null, $st))['events'], 'customer_name') === ['Jul01']);
check('monthly: leap day 29 Feb 2028 is in February', array_column(d(api('GET', '/api/history/monthly?month=2&year=2028', null, $st))['events'], 'customer_name') === ['Leap']);
check('monthly: March 2028 is empty', d(api('GET', '/api/history/monthly?month=3&year=2028', null, $st))['period']['event_count'] === 0);
check('monthly: a future event is found in its own month', d(api('GET', '/api/history/monthly?month=1&year=2030', null, $st))['period']['event_count'] === 1);
check('monthly: current month (by creation date) has none of these', d(api('GET', '/api/history/monthly?month=' . (int) gmdate('n') . '&year=' . gmdate('Y'), null, $st))['period']['event_count'] === 0);
$def = api('GET', '/api/history/monthly', null, $st);
check('monthly: defaults to the current month without parameters', $def['status'] === 200 && preg_match('/^\d{4}-\d{2}-01$/', d($def)['period']['from']) === 1);
check('daily/weekly default to today without parameters', api('GET', '/api/history/daily', null, $st)['status'] === 200 && api('GET', '/api/history/weekly', null, $st)['status'] === 200);

section('History: search, sorting, pagination');
$q = fn (string $url) => api('GET', $url, null, $st);
check('search by customer name (partial, case-insensitive)', array_column(d($q('/api/history/monthly?month=6&year=2026&search=wed17'))['events'], 'customer_name') === ['Wed17b', 'Wed17a']);
check('search by Tamil name', array_column(d($q('/api/history/monthly?month=6&year=2026&search=' . rawurlencode('கோபால')))['events'], 'customer_name') === ['கோபாலன் Tamil']);
check('search by phone (partial)', array_column(d($q('/api/history/monthly?month=6&year=2026&phone=900000017'))['events'], 'customer_name') === ['Wed17b', 'Wed17a']);
check('search matches phone typed with spaces/dashes', array_column(d($q('/api/history/monthly?month=6&year=2026&search=' . rawurlencode('9444-412 345')))['events'], 'customer_name') === ['கோபாலன் Tamil']);
check('name= filter works on its own', count(d($q('/api/history/monthly?month=6&year=2026&name=Mon'))['events']) === 2);
check('LIKE wildcards are literal: "%" does not match everything', array_column(d($q('/api/history/monthly?month=6&year=2026&search=' . rawurlencode('100%')))['events'], 'customer_name') === ['100% Sure_Co']);
check('LIKE wildcard "_" is literal', d($q('/api/history/monthly?month=6&year=2026&name=' . rawurlencode('Sure_C')))['pagination']['total'] === 1 && d($q('/api/history/monthly?month=6&year=2026&name=' . rawurlencode('Sure?C')))['pagination']['total'] === 0);
$s = d($q('/api/history/monthly?month=6&year=2026&search=Mon'));
check('period count stays the whole month while pagination.total reflects the search', $s['period']['event_count'] === 8 && $s['pagination']['total'] === 2);
$new = array_column(d($q('/api/history/monthly?month=6&year=2026&sort=newest&per_page=100'))['events'], 'event_code');
$old = array_column(d($q('/api/history/monthly?month=6&year=2026&sort=oldest&per_page=100'))['events'], 'event_code');
$newDates = array_column(d($q('/api/history/monthly?month=6&year=2026&sort=newest&per_page=100'))['events'], 'event_date');
check('sort=newest orders by event_date descending (default)', $newDates === ['2026-06-30', '2026-06-22', '2026-06-21', '2026-06-19', '2026-06-18', '2026-06-17', '2026-06-17', '2026-06-15'], implode(',', $newDates));
check('sort=oldest is the exact reverse', $old === array_reverse($new));
$same = array_column(d($q('/api/history/daily?date=2026-06-17&sort=oldest'))['events'], 'event_time');
check('same-day events are ordered by time', $same === ['07:00', '19:30']);
$p1 = d($q('/api/history/monthly?month=6&year=2026&per_page=3&page=1'));
$p2 = d($q('/api/history/monthly?month=6&year=2026&per_page=3&page=2'));
$p3 = d($q('/api/history/monthly?month=6&year=2026&per_page=3&page=3'));
check('pagination: 8 events, 3 per page -> 3 pages', $p1['pagination'] === ['page' => 1, 'per_page' => 3, 'total' => 8, 'total_pages' => 3]);
check('pagination: pages are 3, 3 and 2 events with no overlap', count($p1['events']) === 3 && count($p2['events']) === 3 && count($p3['events']) === 2
    && count(array_unique(array_merge(array_column($p1['events'], 'id'), array_column($p2['events'], 'id'), array_column($p3['events'], 'id')))) === 8);
check('pagination: page beyond the end -> empty list', d($q('/api/history/monthly?month=6&year=2026&page=9'))['events'] === []);
check('/api/events lists everything with date_from/date_to filters', d($q('/api/events?date_from=2026-06-20&date_to=2026-06-30&per_page=100'))['pagination']['total'] === 3);
check('date_from cannot widen a weekly window', d($q('/api/history/weekly?date=2026-06-18&date_from=2026-06-01'))['pagination']['total'] === 6 && d($q('/api/history/weekly?date=2026-06-18&date_from=2026-06-18'))['pagination']['total'] === 3);
check('list rows carry food count and has_pdf', ($r = d($q('/api/history/daily?date=2026-06-17'))['events'][0]) && $r['food_item_count'] === 0 && $r['has_pdf'] === false);
foreach (['date=2026-13-01', 'date=yesterday', 'date[]=2026-01-01', 'sort=random', 'page=0', 'page=abc', 'per_page=101', 'per_page=0'] as $badq) {
    check("history rejects bad parameter {$badq}", $q('/api/history/daily?' . $badq)['status'] === 422);
}
check('monthly rejects month=13 and year=1999', $q('/api/history/monthly?month=13&year=2026')['status'] === 422 && $q('/api/history/monthly?month=1&year=1999')['status'] === 422);

section('SQL injection and output safety');
$tables = fn () => (int) $adminPdo->query("SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='vs_api_test'")->fetchColumn();
$before = $tables();
$beforeEv = (int) $adminPdo->query('SELECT COUNT(*) FROM events')->fetchColumn();
$payloads = ["' OR '1'='1", "'; DROP TABLE events; --", "x' UNION SELECT username,password_hash,1,1,1,1,1,1,1,1,1,1,1,1,1,1 FROM users -- ", '" OR ""="', "1; DELETE FROM events", "\\' OR 1=1 #"];
$leak = false;
$all = true;
foreach ($payloads as $pl) {
    foreach (['search', 'name', 'phone'] as $field) {
        $x = $q('/api/history/monthly?month=6&year=2026&' . $field . '=' . rawurlencode($pl));
        $all = $all && $x['status'] === 200 && $x['json']['data']['pagination']['total'] === 0;
        $leak = $leak || str_contains($x['raw'], '$2y$');
    }
}
check('injection strings in search/name/phone find nothing and return 200', $all);
check('no password hash leaked by a UNION attempt', !$leak);
$lg = login("admin' --", "' OR '1'='1");
check("login with SQL injection ( admin' -- ) -> 401", $lg['status'] === 401);
check('login with injection in password -> 401', login('owner', "' OR '1'='1")['status'] === 401);
check('injection in date parameter -> 422', $q("/api/history/daily?date=" . rawurlencode("2026-06-17' OR '1'='1"))['status'] === 422);
check('injection in sort parameter -> 422', $q('/api/history/daily?sort=' . rawurlencode('id; DROP TABLE events')) ['status'] === 422);
check('injection in numeric parameters -> 422', $q('/api/history/monthly?month=' . rawurlencode('1 OR 1=1') . '&year=2026')['status'] === 422 && $q('/api/history/daily?page=' . rawurlencode('1;DROP TABLE users'))['status'] === 422);
check('injection in the event id path -> 404, nothing executed', api('GET', '/api/events/' . rawurlencode('1 OR 1=1'), null, $st)['status'] === 404 && api('GET', '/api/events/' . rawurlencode("1'; DROP TABLE events;--"), null, $st)['status'] === 404);
$evil = "Robert'); DROP TABLE events;-- <script>alert(1)</script>";
$inj = api('POST', '/api/events', ev(['customer_name' => $evil, 'event_location' => "L' OR '1'='1", 'food_items' => [['item_name' => "x'); DELETE FROM users;--", 'quantity' => '<img src=x onerror=alert(1)>']]]), $st);
check('hostile text is stored as plain data, exactly as typed', $inj['status'] === 201 && d($inj)['customer_name'] === $evil && $adminPdo->query('SELECT customer_name FROM events WHERE id=' . d($inj)['id'])->fetchColumn() === $evil);
check('JSON output escapes < > & so it cannot be injected into HTML', !str_contains($inj['raw'], '<script>') && !str_contains($inj['raw'], '<img') && str_contains($inj['raw'], '\u003Cscript\u003E'));
check('tables and rows are all still there after every injection attempt', $tables() === $before && (int) $adminPdo->query('SELECT COUNT(*) FROM events')->fetchColumn() === $beforeEv + 1 && (int) $adminPdo->query('SELECT COUNT(*) FROM users')->fetchColumn() >= 5);
$ctl = api('POST', '/api/events', ev(['customer_name' => "Name\x00With\x07Control"]), $st);
check('control characters are stripped from text', $ctl['status'] === 201 && d($ctl)['customer_name'] === 'NameWithControl');
check('invalid UTF-8 is rejected, not stored', api('POST', '/api/events', null, $st, ['raw_body' => '{"customer_name":"\xff\xfe"}'])['status'] === 400);
check('JSON response content type is application/json', str_starts_with($inj['headers']['content-type'] ?? '', 'application/json'));
check('database error details never reach the client', !preg_match('/SQLSTATE|PDOException|mysql/i', $x['raw'] ?? ''));

// ------------------------------------------------------------------ PDFs
section('PDF storage');
$pdfPath = dirname($root) . '/assets/pdf/Varma_Sharma_Caterers_Event_Form_updated.pdf';
$pdfBytes = file_get_contents($pdfPath);
$pdfSha = hash('sha256', $pdfBytes);
$pe = d(api('POST', '/api/events', ev(), $st));
$pid = $pe['id'];
$file = fn (string $path = null, string $mime = 'application/pdf', string $name = 'event.pdf') => new CURLFile($path ?? $pdfPath, $mime, $name);
$up1 = api('POST', "/api/events/{$pid}/pdfs", null, $st, ['multipart' => ['pdf' => $file(), 'sha256' => $pdfSha, 'row_version' => '1']]);
check('upload a PDF -> 201, version 1, SHA-256 returned and matching', $up1['status'] === 201 && d($up1)['version'] === 1 && d($up1)['sha256'] === $pdfSha && d($up1)['file_size'] === strlen($pdfBytes), brief($up1));
check('file name is built from the event code', d($up1)['file_name'] === $pe['event_code'] . '-v1.pdf');
$dbPdf = $adminPdo->query("SELECT * FROM event_pdfs WHERE event_id={$pid}")->fetch();
check('metadata stored in event_pdfs (path, size, sha256, generated_by, is_current)', $dbPdf['sha256'] === $pdfSha && (int) $dbPdf['file_size'] === strlen($pdfBytes) && (int) $dbPdf['generated_by'] === $staff1Id && (int) $dbPdf['is_current'] === 1);
$stored = $tmp . '/pdfs/' . $dbPdf['file_path'];
check('file exists on disk under the private storage folder with a random name', is_file($stored) && hash_file('sha256', $stored) === $pdfSha && !str_contains($dbPdf['file_path'], $pe['event_code']) && preg_match('#^\d{4}/\d{2}/[a-f0-9]{32}\.pdf$#', $dbPdf['file_path']) === 1);
check('storage folder is not inside backend/public', !str_starts_with(realpath($tmp . '/pdfs') . '/', realpath($root . '/public') . '/'));
check('default storage folder (backend/storage/pdfs) is outside public too', !str_starts_with(realpath($root . '/storage/pdfs') . '/', realpath($root . '/public') . '/'));
$view = api('GET', "/api/events/{$pid}/pdfs/current", null, $st2);
check('another staff member views the current PDF inline; bytes identical', $view['status'] === 200 && $view['raw'] === $pdfBytes && str_starts_with($view['headers']['content-type'], 'application/pdf') && str_starts_with($view['headers']['content-disposition'], 'inline'));
check('response includes the SHA-256 header', ($view['headers']['x-content-sha256'] ?? '') === $pdfSha);
$dl = api('GET', "/api/events/{$pid}/pdfs/1/download", null, $st);
check('download returns the file as an attachment', $dl['status'] === 200 && $dl['raw'] === $pdfBytes && str_starts_with($dl['headers']['content-disposition'], 'attachment'));
check('retrieve version by number', api('GET', "/api/events/{$pid}/pdfs/1", null, $st)['raw'] === $pdfBytes);
check('unknown version -> 404', api('GET', "/api/events/{$pid}/pdfs/9", null, $st)['status'] === 404);
$ver = api('GET', "/api/events/{$pid}/pdfs/1/verify", null, $st);
check('verify SHA-256 -> valid', $ver['status'] === 200 && d($ver)['valid'] === true && d($ver)['actual_sha256'] === $pdfSha);

$smallPdf = $tmp . '/v2.pdf';
file_put_contents($smallPdf, "%PDF-1.4\n1 0 obj<</Type/Catalog>>endobj\ntrailer<</Root 1 0 R>>\n%%EOF\n");
$up2 = api('POST', "/api/events/{$pid}/pdfs", null, $st2, ['multipart' => ['pdf' => $file($smallPdf)]]);
check('second upload becomes version 2 (any staff member may generate a PDF)', $up2['status'] === 201 && d($up2)['version'] === 2, brief($up2));
$vs = d(api('GET', "/api/events/{$pid}/pdfs", null, $st));
check('version list: v2 current, v1 kept but not current', count($vs['versions']) === 2 && $vs['versions'][0]['version'] === 2 && $vs['versions'][0]['is_current'] === true && $vs['versions'][1]['is_current'] === false && $vs['versions'][0]['generated_by_name'] === 'Staff Two Renamed');
check('"current" now serves version 2', api('GET', "/api/events/{$pid}/pdfs/current", null, $st)['raw'] === file_get_contents($smallPdf));
check('version 1 can still be retrieved', api('GET', "/api/events/{$pid}/pdfs/1", null, $st)['raw'] === $pdfBytes);
check('exactly one is_current row per event', (int) $adminPdo->query("SELECT COUNT(*) FROM event_pdfs WHERE event_id={$pid} AND is_current=1")->fetchColumn() === 1);
check('event detail and list show the current PDF', d(api('GET', "/api/events/{$pid}", null, $st))['current_pdf']['version'] === 2 && d($q('/api/events?search=' . rawurlencode('')))['events'] !== null);

check('a text file named .pdf is rejected', api('POST', "/api/events/{$pid}/pdfs", null, $st, ['multipart' => ['pdf' => (function () use ($tmp) { file_put_contents("{$tmp}/fake.pdf", 'not a pdf at all'); return new CURLFile("{$tmp}/fake.pdf", 'application/pdf', 'x.pdf'); })()]])['status'] === 422);
check('an HTML/script file renamed to .pdf is rejected', api('POST', "/api/events/{$pid}/pdfs", null, $st, ['multipart' => ['pdf' => (function () use ($tmp) { file_put_contents("{$tmp}/x.pdf", '<html><script>alert(1)</script></html>'); return new CURLFile("{$tmp}/x.pdf", 'application/pdf', 'x.pdf'); })()]])['status'] === 422);
check('a PDF header with no end marker (truncated) is rejected', api('POST', "/api/events/{$pid}/pdfs", null, $st, ['multipart' => ['pdf' => (function () use ($tmp) { file_put_contents("{$tmp}/t.pdf", "%PDF-1.4\n" . str_repeat('a', 3000)); return new CURLFile("{$tmp}/t.pdf", 'application/pdf', 't.pdf'); })()]])['status'] === 422);
file_put_contents($tmp . '/big.pdf', "%PDF-1.4\n" . str_repeat('A', 1500000) . "\n%%EOF\n");
$bigR = api('POST', "/api/events/{$pid}/pdfs", null, $st, ['multipart' => ['pdf' => $file($tmp . '/big.pdf')]]);
check('a PDF over the size limit (1 MB in tests) -> 413', $bigR['status'] === 413 && code($bigR) === 'FILE_TOO_LARGE', brief($bigR));
file_put_contents($tmp . '/huge.pdf', "%PDF-1.4\n" . str_repeat('A', 9000000) . "\n%%EOF\n");
check('a body larger than PHP post_max_size -> 413, not a confusing error', api('POST', "/api/events/{$pid}/pdfs", null, $st, ['multipart' => ['pdf' => $file($tmp . '/huge.pdf')]])['status'] === 413);
check('missing file field -> 422', api('POST', "/api/events/{$pid}/pdfs", null, $st, ['multipart' => ['other' => 'x']])['status'] === 422);
check('wrong sha256 claim -> 422', api('POST', "/api/events/{$pid}/pdfs", null, $st, ['multipart' => ['pdf' => $file(), 'sha256' => str_repeat('0', 64)]])['status'] === 422);
$stalePdf = api('POST', "/api/events/{$pid}/pdfs", null, $st, ['multipart' => ['pdf' => $file(), 'row_version' => '99']]);
check('PDF generated from a stale event version -> 409', $stalePdf['status'] === 409);
check('rejected uploads left no database rows and no orphan files', (int) $adminPdo->query("SELECT COUNT(*) FROM event_pdfs WHERE event_id={$pid}")->fetchColumn() === 2 && count(glob($tmp . '/pdfs/*/*/*.pdf')) === 2);

$par = parallel(array_fill(0, 5, ['POST', "/api/events/{$pid}/pdfs", null, $st, ['multipart' => ['pdf' => new CURLFile($smallPdf, 'application/pdf', 'p.pdf')]]]));
$vers = array_map(fn ($x) => d($x)['version'] ?? null, $par);
sort($vers);
check('5 simultaneous uploads get 5 distinct version numbers (3..7)', $vers === [3, 4, 5, 6, 7], json_encode($vers));
check('still exactly one current version after the race', (int) $adminPdo->query("SELECT COUNT(*) FROM event_pdfs WHERE event_id={$pid} AND is_current=1")->fetchColumn() === 1);

file_put_contents($stored, 'tampered');
$vt = api('GET', "/api/events/{$pid}/pdfs/1/verify", null, $st);
check('tampered file: verify reports valid=false', $vt['status'] === 200 && d($vt)['valid'] === false);
$vg = api('GET', "/api/events/{$pid}/pdfs/1", null, $st);
check('tampered file is NOT served (500 PDF_INTEGRITY_ERROR)', $vg['status'] === 500 && code($vg) === 'PDF_INTEGRITY_ERROR' && !str_contains($vg['raw'], 'tampered'));
check('integrity failure is audit-logged', (int) $adminPdo->query("SELECT COUNT(*) FROM activity_logs WHERE action='pdf.integrity_failed'")->fetchColumn() >= 2);
file_put_contents($stored, $pdfBytes);
check('restored file verifies again', d(api('GET', "/api/events/{$pid}/pdfs/1/verify", null, $st))['valid'] === true);
unlink($stored);
check('missing file: verify -> valid=false, file_exists=false', ($m = d(api('GET', "/api/events/{$pid}/pdfs/1/verify", null, $st))) && $m['valid'] === false && $m['file_exists'] === false);
file_put_contents($stored, $pdfBytes);
$adminPdo->exec("UPDATE event_pdfs SET file_path='../../../../../../etc/passwd' WHERE event_id={$pid} AND version=2");
check('path traversal in file_path is refused (file outside storage never served)', api('GET', "/api/events/{$pid}/pdfs/2", null, $st)['status'] === 500);
// Year boundary, more than one page of 100, and a long Tamil note.
foreach (['2030-12-30', '2030-12-31', '2031-01-05', '2031-01-06'] as $day) {
    $mkEvent("Year{$day}", $day);
}
$yw = d(api('GET', '/api/history/weekly?date=2031-01-01', null, $st));
check('weekly: window crosses the year boundary', $yw['period']['from'] === '2030-12-30' && $yw['period']['to'] === '2031-01-05' && $yw['period']['event_count'] === 3, json_encode($yw['period']));
check('monthly: December 2030 and January 2031 are separate', d(api('GET', '/api/history/monthly?month=12&year=2030', null, $st))['period']['event_count'] === 2 && d(api('GET', '/api/history/monthly?month=1&year=2031', null, $st))['period']['event_count'] === 2);
for ($n = 0; $n < 105; $n++) {
    $mkEvent("Bulk{$n}", '2032-03-10');
}
$p1 = d(api('GET', '/api/history/daily?date=2032-03-10&per_page=100', null, $st));
$p2 = d(api('GET', '/api/history/daily?date=2032-03-10&per_page=100&page=2', null, $st));
$ids = array_column(array_merge($p1['events'], $p2['events']), 'id');
check('105 events come back over two pages with none lost or repeated', $p1['pagination']['total_pages'] === 2 && count($p2['events']) === 5 && count(array_unique($ids)) === 105);
$long = trim(str_repeat('நீண்ட தமிழ்க் குறிப்பு. ', 40));
$ln = api('POST', '/api/events', ev(['notes' => $long]), $st);
check('a long Tamil note is stored unchanged', $ln['status'] === 201 && d($ln)['notes'] === $long, brief($ln));

// The app's copy under flutter_app/assets differs on purpose: its retired staff rows are covered.
check('the original client PDF is byte-identical to the one in the Stage 0 checksum list', str_contains((string) file_get_contents(dirname($root) . '/docs/ASSET_CHECKSUMS.sha256'), $pdfSha));

section('Events: Veg / Non-Veg counts and legacy records');
foreach (['veg only' => [40, null], 'non-veg only' => [null, 25], 'both' => [40, 25]] as $label => [$veg, $non]) {
    $r = api('POST', '/api/events', ev(['veg_count' => $veg, 'non_veg_count' => $non]), $st);
    $g = d(api('GET', '/api/events/' . d($r)['id'], null, $st));
    check("{$label}: saved and read back", $r['status'] === 201 && $g['veg_count'] === $veg && $g['non_veg_count'] === $non, brief($r));
}
foreach ([0, -1, 100001, 'abc', 1.5, ''] as $value) {
    check('invalid count rejected: ' . var_export($value, true), api('POST', '/api/events', ev(['veg_count' => $value]), $st)['status'] === 422);
}
$old = d(api('POST', '/api/events', ev(['staff' => []]), $st));
$oid = $old['id'];
check('an event without counts reads back as null', $old['veg_count'] === null && $old['non_veg_count'] === null && $old['legacy_persons'] === null);
$adminPdo->exec("INSERT INTO event_staff (event_id, staff_type, name_or_count) VALUES ({$oid},'persons','150'), ({$oid},'ladies','4'), ({$oid},'driver','Kumar')");
$g = d(api('GET', "/api/events/{$oid}", null, $st));
check('legacy record: retired staff hidden, old persons value returned', $g['staff'] === [] && $g['legacy_persons']['name_or_count'] === '150');
$p = api('PUT', "/api/events/{$oid}", ev(['row_version' => 1, 'veg_count' => 100, 'non_veg_count' => 50, 'staff' => [['staff_type' => 'cleaning', 'name_or_count' => '2']]]), $st);
check('legacy record can be edited', $p['status'] === 200 && d($p)['veg_count'] === 100 && d($p)['non_veg_count'] === 50, brief($p));
check('editing keeps the retired rows in MySQL', (int) $adminPdo->query("SELECT COUNT(*) FROM event_staff WHERE event_id={$oid} AND staff_type IN ('persons','ladies','driver')")->fetchColumn() === 3);
$p = api('PUT', "/api/events/{$oid}", ev(['row_version' => 2, 'staff' => []]), $st);
check('an update that omits the counts keeps them', d($p)['veg_count'] === 100 && d($p)['non_veg_count'] === 50);
$p = api('PUT', "/api/events/{$oid}", ev(['row_version' => 3, 'veg_count' => null, 'non_veg_count' => 50, 'staff' => []]), $st);
check('null clears an unselected category', d($p)['veg_count'] === null && d($p)['non_veg_count'] === 50);

section('Migration 002');
$migrate = function () use ($adminPdo, $root): void {
    $sql = (string) preg_replace('/^--.*$/m', '', (string) file_get_contents(dirname($root) . '/database/migrations/002_veg_non_veg_counts.sql'));
    foreach (array_filter(array_map('trim', preg_split('/;\s*$/m', $sql))) as $statement) {
        $adminPdo->exec($statement);
    }
};
$columns = fn () => (int) $adminPdo->query("SELECT COUNT(*) FROM information_schema.columns WHERE table_schema = DATABASE() AND table_name = 'events' AND column_name IN ('veg_count','non_veg_count')")->fetchColumn();
$checks = fn () => (int) $adminPdo->query("SELECT COUNT(*) FROM information_schema.table_constraints WHERE table_schema = DATABASE() AND table_name = 'events' AND constraint_name IN ('chk_events_veg','chk_events_non_veg')")->fetchColumn();
$snapshot = fn () => $adminPdo->query('SELECT id, customer_name, event_date, row_version FROM events ORDER BY id')->fetchAll();
$drop = function (string ...$sql) use ($adminPdo): void {
    foreach ($sql as $statement) {
        $adminPdo->exec("ALTER TABLE events {$statement}");
    }
};
$before = $snapshot();

$drop('DROP COLUMN veg_count', 'DROP COLUMN non_veg_count');
$adminPdo->exec('DELETE FROM schema_version WHERE version = 2');
$migrate();
check('migration: version 1 database gets both columns and both checks', $columns() === 2 && $checks() === 2);
$migrate();
check('migration: second run succeeds and changes nothing', $columns() === 2 && $checks() === 2);

foreach (['veg_count' => 'non_veg_count', 'non_veg_count' => 'veg_count'] as $kept => $missing) {
    $adminPdo->exec("UPDATE events SET {$kept} = 7 WHERE id = {$oid}");
    $drop("DROP COLUMN {$missing}");
    $migrate();
    check("migration: only {$kept} present, {$missing} is added", $columns() === 2 && $checks() === 2);
    check("migration: existing {$kept} value is preserved", (int) $adminPdo->query("SELECT {$kept} FROM events WHERE id = {$oid}")->fetchColumn() === 7);
}

$drop('DROP CONSTRAINT chk_events_veg', 'DROP CONSTRAINT chk_events_non_veg');
$migrate();
check('migration: columns present without checks, checks are added', $checks() === 2);
$drop('DROP CONSTRAINT chk_events_veg');
$adminPdo->exec("UPDATE events SET veg_count = 0 WHERE id = {$oid}");
$migrate();
check('migration: out-of-range value is kept and its check skipped', $checks() === 1 && (int) $adminPdo->query("SELECT veg_count FROM events WHERE id = {$oid}")->fetchColumn() === 0);
$adminPdo->exec("UPDATE events SET veg_count = NULL WHERE id = {$oid}");
$migrate();
check('migration: check is added once the value is corrected', $checks() === 2);
check('migration: every event record is preserved', $snapshot() === $before);

// ------------------------------------------------------------------ Misc / audit / least privilege
section('Audit log and database privileges');
$logs = api('GET', '/api/activity-logs?per_page=100', null, $adminTok);
$actions = array_unique(array_column(d($logs)['logs'], 'action'));
check('admin reads activity logs', $logs['status'] === 200 && d($logs)['pagination']['total'] > 20);
foreach (['auth.login', 'auth.logout', 'auth.login_failed', 'auth.password_changed', 'event.create', 'event.update', 'user.create', 'catalog.create', 'pdf.upload'] as $a) {
    check("log contains {$a}", in_array($a, $actions, true) || (int) $adminPdo->query("SELECT COUNT(*) FROM activity_logs WHERE action='{$a}'")->fetchColumn() > 0);
}
$dump = $adminPdo->query('SELECT GROUP_CONCAT(COALESCE(details, "")) FROM activity_logs')->fetchColumn();
check('no password or token ever appears in the audit log', !str_contains((string) $dump, $adminPass) && !str_contains((string) $dump, $staffPass) && !str_contains((string) $dump, $adminTok));
check('activity-log filter by action', count(d(api('GET', '/api/activity-logs?action=event.delete', null, $adminTok))['logs']) === 1);
$limited = new PDO('mysql:host=' . (getenv('TEST_DB_HOST') ?: '127.0.0.1') . ";dbname={$dbName}", $dbUser, $dbPass, [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION]);
$denied = 0;
foreach (["UPDATE activity_logs SET action='x'", 'DELETE FROM activity_logs', 'DROP TABLE events', 'CREATE TABLE zz (a int)', 'DELETE FROM schema_version'] as $sql) {
    try { $limited->exec($sql); } catch (PDOException) { $denied++; }
}
check('the API database account cannot alter/delete audit logs, drop or create tables', $denied === 5, "denied {$denied}/5");

section('Tools');
$adminPdo->exec("UPDATE users SET failed_login_count=9, locked_until=UTC_TIMESTAMP()+INTERVAL 1 HOUR WHERE username='staff1'");
$newPw = pw();
[$rc, $out] = $runTool('reset_admin_password.php', ['--username=staff1'], $newPw);
check('reset_admin_password.php resets a password from the server', $rc === 0, $out);
$lr = login('staff1', $newPw);
check('reset clears lockouts and forces a password change', $lr['status'] === 200 && d($lr)['user']['must_change_password'] === true);
check('reset signs out old sessions', api('GET', '/api/auth/me', null, $st)['status'] === 401);
[$rc] = $runTool('reset_admin_password.php', ['--username=ghost'], $newPw);
check('reset_admin_password.php fails for an unknown user', $rc === 1);
check('schema_version table present and populated', (int) $adminPdo->query('SELECT COUNT(*) FROM schema_version')->fetchColumn() === 2);

echo "\n==============================================\n";
// ------------------------------------------------------------------ Four Admin accounts
section('Four Admin accounts: sessions, shared records, permissions');
$adminPdo->exec('DELETE FROM login_attempts');
$usersBefore = $adminPdo->query('SELECT id, username, password_hash FROM users ORDER BY id')->fetchAll();
$rowOf = fn (string $u): array => $adminPdo->query('SELECT id, username, password_hash, full_name, phone, role, is_active, must_change_password, deleted_at FROM users WHERE username = ' . $adminPdo->quote($u))->fetch();
$ownerBefore = $rowOf('owner');
$four = [];
foreach ([1, 2, 3, 4] as $n) {
    $temp = pw();
    $r = api('POST', '/api/users', ['username' => "admin{$n}", 'full_name' => "Admin {$n}", 'password' => $temp, 'role' => 'admin'], $adminTok);
    check("main admin creates admin{$n} with role admin", $r['status'] === 201 && d($r)['role'] === 'admin', brief($r));
    $t = tokenOf("admin{$n}", $temp);
    check("admin{$n} must change the temporary password before using the app", code(api('GET', '/api/events', null, $t)) === 'PASSWORD_CHANGE_REQUIRED');
    $password = pw();
    api('POST', '/api/auth/change-password', ['current_password' => $temp, 'new_password' => $password], $t);
    api('POST', '/api/auth/logout', null, $t);
    $four[$n] = ['id' => (int) d($r)['id'], 'password' => $password];
}
$logins = parallel(array_map(fn ($n) => ['POST', '/api/auth/login', ['username' => "admin{$n}", 'password' => $four[$n]['password']], null, []], [1, 2, 3, 4]));
foreach ([1, 2, 3, 4] as $n) {
    $four[$n]['token'] = d($logins[$n - 1])['token'] ?? '';
    check("admin{$n} signs in while the other three sign in at the same moment", $logins[$n - 1]['status'] === 200 && d($logins[$n - 1])['user']['role'] === 'admin', brief($logins[$n - 1]));
}
$tok = fn (int $n): string => $four[$n]['token'];
check('the four sessions have four different tokens', count(array_unique(array_column($four, 'token'))) === 4);
$hashes = $adminPdo->query("SELECT password_hash FROM users WHERE username IN ('admin1','admin2','admin3','admin4')")->fetchAll(PDO::FETCH_COLUMN);
check('four salted password hashes, no plain text', count(array_unique($hashes)) === 4 && array_filter($hashes, fn ($h) => password_get_info($h)['algoName'] === 'unknown') === []);
check('no existing user record was removed or re-hashed', $usersBefore === $adminPdo->query('SELECT id, username, password_hash FROM users WHERE id <= ' . (int) end($usersBefore)['id'] . ' ORDER BY id')->fetchAll());

$shared = d(api('POST', '/api/events', ev(['customer_name' => 'Shared Event', 'event_date' => '2033-05-05', 'event_time' => '18:30', 'veg_count' => 100, 'non_veg_count' => 40]), $tok(1)));
$sid = $shared['id'];
check('admin1 creates an event, recorded as its creator', $shared['created_by'] === $four[1]['id'] && $shared['created_by_name'] === 'Admin 1');
check('18:30 is stored and returned as 24-hour 18:30', $shared['event_time'] === '18:30' && $adminPdo->query("SELECT event_time FROM events WHERE id={$sid}")->fetchColumn() === '18:30:00');
foreach ([2, 3, 4] as $n) {
    check("admin{$n} can view admin1's event", d(api('GET', "/api/events/{$sid}", null, $tok($n)))['customer_name'] === 'Shared Event');
    check("admin{$n} sees it in history", in_array($sid, array_column(d(api('GET', '/api/history/daily?date=2033-05-05', null, $tok($n)))['events'], 'id'), true));
}
$u = api('PUT', "/api/events/{$sid}", ev(['row_version' => 1, 'customer_name' => 'Edited by Admin 2', 'event_date' => '2033-05-05']), $tok(2));
check('admin2 edits the event, recorded as last editor', $u['status'] === 200 && d($u)['updated_by_name'] === 'Admin 2' && d($u)['created_by_name'] === 'Admin 1', brief($u));
check('admin3 sees the updated data', d(api('GET', "/api/events/{$sid}", null, $tok(3)))['customer_name'] === 'Edited by Admin 2');
$stale = api('PUT', "/api/events/{$sid}", ev(['row_version' => 1, 'customer_name' => 'Stale write']), $tok(3));
check('a save based on the old version is refused with 409', $stale['status'] === 409 && code($stale) === 'VERSION_CONFLICT');
check('the newer data was not overwritten', d(api('GET', "/api/events/{$sid}", null, $tok(4)))['customer_name'] === 'Edited by Admin 2');

for ($round = 1; $round <= 5; $round++) {
    $version = d(api('GET', "/api/events/{$sid}", null, $tok(1)))['row_version'];
    $race = parallel(array_map(fn ($n) => ['PUT', "/api/events/{$sid}", ev(['row_version' => $version, 'customer_name' => "Round {$round} admin{$n}", 'event_date' => '2033-05-05']), $tok($n), []], [1, 2, 3, 4]));
    $codes = array_column($race, 'status');
    sort($codes);
    $winner = array_values(array_filter($race, fn ($x) => $x['status'] === 200));
    $now = d(api('GET', "/api/events/{$sid}", null, $tok(1)));
    check("simultaneous edit round {$round}: exactly one save wins, three get 409", $codes === [200, 409, 409, 409] && $now['row_version'] === $version + 1 && $now['customer_name'] === d($winner[0])['customer_name'], json_encode($codes));
}
$made = parallel(array_map(fn ($n) => ['POST', '/api/events', ev(['customer_name' => "Parallel {$n}", 'event_date' => '2033-06-06']), $tok($n), []], [1, 2, 3, 4]));
check('four simultaneous creates all succeed with unique event codes', array_column($made, 'status') === [201, 201, 201, 201] && count(array_unique(array_map(fn ($x) => d($x)['event_code'], $made))) === 4);
foreach ([1, 2, 3, 4] as $n) {
    $r = api('POST', "/api/events/{$sid}/pdfs", null, $tok($n), ['multipart' => ['pdf' => new CURLFile($smallPdf, 'application/pdf', 'a.pdf')]]);
    check("admin{$n} stores a PDF", $r['status'] === 201, brief($r));
    check("admin{$n} downloads a PDF", api('GET', "/api/events/{$sid}/pdfs/current/download", null, $tok($n))['raw'] === file_get_contents($smallPdf));
}
foreach ([1, 2, 3, 4] as $n) {
    $users = api('GET', '/api/users', null, $tok($n));
    check("admin{$n} can list users, without any password hash", $users['status'] === 200 && !str_contains($users['raw'], 'password_hash') && !str_contains($users['raw'], '$2y$'));
    check("admin{$n} reads activity logs and reset requests", api('GET', '/api/activity-logs', null, $tok($n))['status'] === 200 && api('GET', '/api/password-reset-requests', null, $tok($n))['status'] === 200);
    $food = api('POST', '/api/food-catalog', ['name' => "Item by admin{$n}"], $tok($n));
    check("admin{$n} adds a food item", $food['status'] === 201, brief($food));
    $other = $four[$n % 4 + 1]['id'];
    check("admin{$n} can edit another admin's account", api('PUT', "/api/users/{$other}", ['phone' => "987650000{$n}"], $tok($n))['status'] === 200);
    $own = d(api('POST', '/api/events', ev(['event_date' => '2033-07-07']), $tok($n % 4 + 1)))['id'];
    check("admin{$n} can delete another admin's event", api('DELETE', "/api/events/{$own}", null, $tok($n))['status'] === 200);
}

section('Existing Admin is preserved and new Admins have equal rights');
check('the existing Admin row is identical after the new accounts were created and used', $ownerBefore === $rowOf('owner'), 'row changed');
foreach ([1, 2, 3, 4] as $n) {
    $item = d(api('POST', '/api/food-catalog', ['name' => "Editable {$n}"], $tok($n)))['id'];
    check("admin{$n} edits a food item", api('PUT', "/api/food-catalog/{$item}", ['name' => "Edited {$n}"], $tok($n))['status'] === 200);
    check("admin{$n} deactivates a food item", api('PATCH', "/api/food-catalog/{$item}/status", ['is_active' => false], $tok($n))['status'] === 200);
    $staff = api('POST', '/api/users', ['username' => "helper{$n}", 'full_name' => "Helper {$n}", 'password' => pw()], $tok($n));
    check("admin{$n} creates a user; without the Admin switch it is staff", $staff['status'] === 201 && d($staff)['role'] === 'staff', brief($staff));
    check("admin{$n} deactivates that user", api('PATCH', '/api/users/' . d($staff)['id'] . '/status', ['is_active' => false], $tok($n))['status'] === 200);
}

section('Reset of an unknown Admin password (server tool)');
$ownerSession = tokenOf('owner', $adminPass);
$temporary = pw();
[$rc, $out] = $runTool('reset_admin_password.php', ['--username=owner'], $temporary);
$ownerAfter = $rowOf('owner');
check('the reset tool succeeds', $rc === 0, $out);
check('it prints no password and no hash', !str_contains($out, $temporary) && !str_contains($out, $adminPass) && !str_contains($out, '$2y$'), $out);
check('it keeps the same account, name and Admin role', array_intersect_key($ownerAfter, array_flip(['id', 'username', 'full_name', 'phone', 'role'])) === array_intersect_key($ownerBefore, array_flip(['id', 'username', 'full_name', 'phone', 'role'])) && $ownerAfter['role'] === 'admin');
check('it stores a new hash, not the text', $ownerAfter['password_hash'] !== $ownerBefore['password_hash'] && password_verify($temporary, $ownerAfter['password_hash']));
check('old sessions and the old password stop working', api('GET', '/api/auth/me', null, $ownerSession)['status'] === 401 && login('owner', $adminPass)['status'] === 401);
$t = tokenOf('owner', $temporary);
check('a password change is required before anything else', code(api('GET', '/api/events', null, $t)) === 'PASSWORD_CHANGE_REQUIRED');
$adminPass = pw();
check('the owner sets a new password', api('POST', '/api/auth/change-password', ['current_password' => $temporary, 'new_password' => $adminPass], $t)['status'] === 200);
foreach ([2, 3, 4] as $n) {
    check("admin{$n} is not affected by the reset", login("admin{$n}", $four[$n]['password'])['status'] === 200);
}

section('Four Admin accounts: independent passwords and sessions');
$second = tokenOf('admin1', $four[1]['password']);
$new1 = pw();
$cp = api('POST', '/api/auth/change-password', ['current_password' => $four[1]['password'], 'new_password' => $new1], $tok(1));
check('admin1 changes own password', $cp['status'] === 200, brief($cp));
check('admin1 old password stops working, new one works', login('admin1', $four[1]['password'])['status'] === 401 && login('admin1', $new1)['status'] === 200);
check('admin1 other device is signed out', api('GET', '/api/auth/me', null, $second)['status'] === 401);
foreach ([2, 3, 4] as $n) {
    check("admin{$n} password still works", login("admin{$n}", $four[$n]['password'])['status'] === 200);
    check("admin{$n} session is still signed in", api('GET', '/api/events', null, $tok($n))['status'] === 200);
}
check('admin2 logs out', api('POST', '/api/auth/logout', null, $tok(2))['status'] === 200);
check('only admin2 is signed out', api('GET', '/api/events', null, $tok(2))['status'] === 401
    && api('GET', '/api/events', null, $tok(1))['status'] === 200
    && api('GET', '/api/events', null, $tok(3))['status'] === 200
    && api('GET', '/api/events', null, $tok(4))['status'] === 200);
foreach ([['GET', '/api/events'], ['POST', '/api/events'], ['GET', "/api/events/{$sid}"], ['PUT', "/api/events/{$sid}"], ['DELETE', "/api/events/{$sid}"],
          ['GET', '/api/history/daily'], ['GET', "/api/events/{$sid}/pdfs/current/download"], ['GET', '/api/users'], ['POST', '/api/users'], ['GET', '/api/food-catalog']] as [$m, $path]) {
    check("unauthorised {$m} " . preg_replace('/\d+/', '{id}', $path) . ' -> 401', api($m, $path)['status'] === 401);
}

echo "RESULT: {$passed} passed, {$failed} failed\n";
if ($failed) {
    echo "Failed:\n - " . implode("\n - ", $failures) . "\n";
}
exit($failed ? 1 : 0);
