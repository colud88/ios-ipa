<?php
/**
 * PriceAlerts 账号接口（极简实现，可直接丢到站点目录）
 *
 *   POST /api/auth.php?action=register   {email, password, nickname}
 *   POST /api/auth.php?action=login      {email, password}
 *   POST /api/auth.php?action=me         Header: Authorization: Bearer <token>
 *
 * 返回：{"ok":true,"token":"...","user":{"id":"...","email":"...","nickname":"...","createdAt":1700000000}}
 * 错误：{"ok":false,"message":"..."}
 */
declare(strict_types=1);

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: no-store');

$dataDir = __DIR__ . '/data';
if (!is_dir($dataDir)) {
    mkdir($dataDir, 0755, true);
}

function store_read(string $file): array {
    if (!is_file($file)) return [];
    $raw = file_get_contents($file);
    $json = json_decode((string)$raw, true);
    return is_array($json) ? $json : [];
}

function store_write(string $file, array $data): void {
    $tmp = $file . '.tmp';
    file_put_contents($tmp, json_encode($data, JSON_UNESCAPED_UNICODE | JSON_PRETTY_PRINT), LOCK_EX);
    rename($tmp, $file);
}

function fail(string $message, int $code = 400): void {
    http_response_code($code);
    echo json_encode(['ok' => false, 'message' => $message], JSON_UNESCAPED_UNICODE);
    exit;
}

function body(): array {
    $raw = file_get_contents('php://input');
    $json = json_decode((string)$raw, true);
    if (is_array($json)) return $json;
    return $_POST;
}

function bearer(): string {
    $header = $_SERVER['HTTP_AUTHORIZATION'] ?? '';
    if (stripos($header, 'Bearer ') === 0) return trim(substr($header, 7));
    return '';
}

$action = $_GET['action'] ?? '';
$usersFile  = $dataDir . '/users.json';
$tokensFile = $dataDir . '/tokens.json';

$lock = fopen($dataDir . '/auth.lock', 'c');
flock($lock, LOCK_EX);

$users  = store_read($usersFile);
$tokens = store_read($tokensFile);

// 清理过期 token（30 天）
$now = time();
foreach ($tokens as $token => $info) {
    if (($info['expires'] ?? 0) < $now) unset($tokens[$token]);
}

if ($action === 'register') {
    $in = body();
    $email = strtolower(trim((string)($in['email'] ?? '')));
    $password = (string)($in['password'] ?? '');
    $nickname = trim((string)($in['nickname'] ?? ''));

    if (!filter_var($email, FILTER_VALIDATE_EMAIL)) fail('邮箱格式不正确');
    if (strlen($password) < 6) fail('密码至少 6 位');
    if (isset($users[$email])) fail('这个邮箱已经注册过了');

    $user = [
        'id' => bin2hex(random_bytes(8)),
        'email' => $email,
        'nickname' => $nickname !== '' ? $nickname : explode('@', $email)[0],
        'hash' => password_hash($password, PASSWORD_DEFAULT),
        'createdAt' => $now,
    ];
    $users[$email] = $user;

    $token = bin2hex(random_bytes(32));
    $tokens[$token] = ['email' => $email, 'expires' => $now + 86400 * 30];

    store_write($usersFile, $users);
    store_write($tokensFile, $tokens);
    flock($lock, LOCK_UN);

    echo json_encode([
        'ok' => true,
        'token' => $token,
        'user' => ['id' => $user['id'], 'email' => $user['email'],
                   'nickname' => $user['nickname'], 'createdAt' => $user['createdAt']],
    ], JSON_UNESCAPED_UNICODE);
    exit;
}

if ($action === 'login') {
    $in = body();
    $email = strtolower(trim((string)($in['email'] ?? '')));
    $password = (string)($in['password'] ?? '');

    $user = $users[$email] ?? null;
    if (!$user || !password_verify($password, (string)$user['hash'])) {
        fail('邮箱或密码不正确', 401);
    }

    $token = bin2hex(random_bytes(32));
    $tokens[$token] = ['email' => $email, 'expires' => $now + 86400 * 30];
    store_write($tokensFile, $tokens);
    flock($lock, LOCK_UN);

    echo json_encode([
        'ok' => true,
        'token' => $token,
        'user' => ['id' => $user['id'], 'email' => $user['email'],
                   'nickname' => $user['nickname'] ?? '', 'createdAt' => $user['createdAt'] ?? 0],
    ], JSON_UNESCAPED_UNICODE);
    exit;
}

if ($action === 'me') {
    $token = bearer();
    $info = $tokens[$token] ?? null;
    if (!$info) fail('登录已过期，请重新登录', 401);

    $user = $users[$info['email']] ?? null;
    if (!$user) fail('账号不存在', 404);

    flock($lock, LOCK_UN);
    echo json_encode([
        'ok' => true,
        'token' => $token,
        'user' => ['id' => $user['id'], 'email' => $user['email'],
                   'nickname' => $user['nickname'] ?? '', 'createdAt' => $user['createdAt'] ?? 0],
    ], JSON_UNESCAPED_UNICODE);
    exit;
}

flock($lock, LOCK_UN);
fail('未知 action', 404);
