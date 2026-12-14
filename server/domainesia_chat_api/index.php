<?php
declare(strict_types=1);

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: no-store, no-cache, must-revalidate, max-age=0');
header('Pragma: no-cache');

$configPath = '/home/dimasal2/chat_config.php';
if (!is_file($configPath)) {
    $configPath = dirname(__DIR__) . '/chat_config.php';
}
if (!is_file($configPath)) {
    jsonError(500, 'SERVER_MISCONFIGURED', 'Configuration file missing.');
}
$config = require $configPath;
$uploadDir = '/home/dimasal2/chat_uploads';

function jsonResponse(int $status, array $data): never {
    http_response_code($status);
    echo json_encode($data, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    exit;
}

function jsonError(int $status, string $code, string $message, mixed $details = null): never {
    jsonResponse($status, [
        'error' => [
            'code' => $code,
            'message' => $message,
            'details' => $details,
        ],
    ]);
}

function getJsonBody(): array {
    $raw = file_get_contents('php://input');
    if ($raw === false || trim($raw) === '') {
        return [];
    }
    $decoded = json_decode($raw, true);
    if (!is_array($decoded)) {
        jsonError(400, 'INVALID_JSON', 'Request body must be valid JSON.');
    }
    return $decoded;
}

function base64UrlEncode(string $data): string {
    return rtrim(strtr(base64_encode($data), '+/', '-_'), '=');
}

function base64UrlDecode(string $data): string {
    $pad = strlen($data) % 4;
    if ($pad > 0) {
        $data .= str_repeat('=', 4 - $pad);
    }
    $decoded = base64_decode(strtr($data, '-_', '+/'), true);
    return $decoded === false ? '' : $decoded;
}

function createJwt(array $payload, string $secret, int $ttlSeconds = 900): string {
    $now = time();
    $header = base64UrlEncode(json_encode(['alg' => 'HS256', 'typ' => 'JWT']));
    $payload['iat'] = $now;
    $payload['exp'] = $now + $ttlSeconds;
    $body = base64UrlEncode(json_encode($payload));
    $sig = base64UrlEncode(hash_hmac('sha256', "$header.$body", $secret, true));
    return "$header.$body.$sig";
}

function verifyJwt(string $token, string $secret): ?array {
    $parts = explode('.', $token);
    if (count($parts) !== 3) {
        return null;
    }
    [$header, $body, $sig] = $parts;
    $expected = base64UrlEncode(hash_hmac('sha256', "$header.$body", $secret, true));
    if (!hash_equals($expected, $sig)) {
        return null;
    }
    $payload = json_decode(base64UrlDecode($body), true);
    if (!is_array($payload) || !isset($payload['exp']) || (int)$payload['exp'] < time()) {
        return null;
    }
    return $payload;
}

function verifyAdminPassphrase(string $passphrase, string $storedHash): bool {
    if (str_starts_with($storedHash, 'pbkdf2_sha256:')) {
        $parts = explode(':', $storedHash);
        if (count($parts) !== 4) {
            return false;
        }
        $iterations = (int)$parts[1];
        $salt = hex2bin($parts[2]);
        $expected = $parts[3];
        if ($salt === false || $iterations < 100000) {
            return false;
        }
        $derived = hash_pbkdf2('sha256', $passphrase, $salt, $iterations, 64, false);
        return hash_equals($expected, $derived);
    }
    return password_verify($passphrase, $storedHash);
}

function getBearerToken(): ?string {
    $auth = $_SERVER['HTTP_AUTHORIZATION']
        ?? $_SERVER['REDIRECT_HTTP_AUTHORIZATION']
        ?? '';
    if (preg_match('/^Bearer\s+(.+)$/i', trim($auth), $m)) {
        return trim($m[1]);
    }
    return null;
}

function getClientIp(): string {
    return $_SERVER['REMOTE_ADDR'] ?? '0.0.0.0';
}

function connectDb(array $config): PDO {
    $dsn = sprintf(
        'mysql:host=%s;dbname=%s;charset=utf8mb4',
        $config['db_host'],
        $config['db_name']
    );
    return new PDO($dsn, $config['db_user'], $config['db_pass'], [
        PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
        PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
        PDO::ATTR_EMULATE_PREPARES => false,
        PDO::ATTR_STRINGIFY_FETCHES => false,
    ]);
}

function ensureSchema(PDO $pdo): void {
    $pdo->exec("
        CREATE TABLE IF NOT EXISTS chat_users (
            id BIGINT AUTO_INCREMENT PRIMARY KEY,
            nim VARCHAR(64) NOT NULL UNIQUE,
            name VARCHAR(160) NOT NULL,
            role ENUM('user','admin') NOT NULL DEFAULT 'user',
            device_secret_hash VARCHAR(255) NOT NULL,
            muted_until DATETIME NULL,
            is_blocked TINYINT(1) NOT NULL DEFAULT 0,
            block_reason VARCHAR(255) NULL,
            public_key VARCHAR(128) NULL,
            last_seen_at DATETIME NULL,
            presence_state VARCHAR(16) NOT NULL DEFAULT 'online',
            current_activity VARCHAR(120) NULL,
            current_course VARCHAR(160) NULL,
            current_section VARCHAR(120) NULL,
            prodi VARCHAR(120) NULL,
            fakultas VARCHAR(120) NULL,
            semester VARCHAR(32) NULL,
            kelas VARCHAR(64) NULL,
            shift VARCHAR(64) NULL,
            student_status VARCHAR(64) NULL,
            email_masked VARCHAR(120) NULL,
            phone_masked VARCHAR(48) NULL,
            device_model VARCHAR(120) NULL,
            app_version VARCHAR(48) NULL,
            last_ip VARCHAR(64) NULL,
            biodata_verified TINYINT(1) NOT NULL DEFAULT 0,
            created_at DATETIME NOT NULL,
            updated_at DATETIME NOT NULL
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ");
    $pdo->exec("
        CREATE TABLE IF NOT EXISTS chat_admin_audit_logs (
            id BIGINT AUTO_INCREMENT PRIMARY KEY,
            admin_id BIGINT NOT NULL,
            target_user_id BIGINT NULL,
            action VARCHAR(64) NOT NULL,
            details VARCHAR(255) NULL,
            ip VARCHAR(64) NULL,
            created_at DATETIME NOT NULL,
            INDEX idx_admin_created (admin_id, created_at),
            INDEX idx_target_created (target_user_id, created_at)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ");
    $pdo->exec("
        CREATE TABLE IF NOT EXISTS chat_refresh_tokens (
            id BIGINT AUTO_INCREMENT PRIMARY KEY,
            user_id BIGINT NOT NULL,
            token_hash VARCHAR(64) NOT NULL UNIQUE,
            expires_at DATETIME NOT NULL,
            revoked_at DATETIME NULL,
            created_at DATETIME NOT NULL,
            updated_at DATETIME NOT NULL,
            INDEX idx_user_id (user_id)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ");
    $pdo->exec("
        CREATE TABLE IF NOT EXISTS chat_rooms (
            id BIGINT AUTO_INCREMENT PRIMARY KEY,
            type ENUM('group','dm') NOT NULL,
            owner_nim VARCHAR(64) NULL UNIQUE,
            title VARCHAR(160) NOT NULL,
            pinned_message_id BIGINT NULL,
            disappear_seconds INT NULL,
            slow_mode_seconds INT NOT NULL DEFAULT 0,
            announcements_only TINYINT(1) NOT NULL DEFAULT 0,
            last_message_at DATETIME NULL,
            created_at DATETIME NOT NULL,
            updated_at DATETIME NOT NULL
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ");
    $pdo->exec("
        CREATE TABLE IF NOT EXISTS chat_messages (
            id BIGINT AUTO_INCREMENT PRIMARY KEY,
            room_id BIGINT NOT NULL,
            sender_id BIGINT NOT NULL,
            reply_to_id BIGINT NULL,
            content TEXT NOT NULL,
            message_type ENUM('text','api_key_grant','image','poll','document') NOT NULL DEFAULT 'text',
            metadata_json TEXT NULL,
            is_encrypted TINYINT(1) NOT NULL DEFAULT 0,
            edited_at DATETIME NULL,
            expires_at DATETIME NULL,
            read_at DATETIME NULL,
            is_deleted TINYINT(1) NOT NULL DEFAULT 0,
            created_at DATETIME NOT NULL,
            updated_at DATETIME NOT NULL,
            INDEX idx_room_id_id (room_id, id)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ");
    $pdo->exec("
        CREATE TABLE IF NOT EXISTS chat_reactions (
            id BIGINT AUTO_INCREMENT PRIMARY KEY,
            message_id BIGINT NOT NULL,
            user_id BIGINT NOT NULL,
            emoji VARCHAR(16) NOT NULL,
            created_at DATETIME NOT NULL,
            UNIQUE KEY uniq_msg_user_emoji (message_id, user_id, emoji),
            INDEX idx_msg (message_id)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ");
    $pdo->exec("
        CREATE TABLE IF NOT EXISTS chat_typing (
            room_id BIGINT NOT NULL,
            user_id BIGINT NOT NULL,
            user_name VARCHAR(160) NOT NULL,
            updated_at DATETIME NOT NULL,
            PRIMARY KEY (room_id, user_id)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ");
    $pdo->exec("
        CREATE TABLE IF NOT EXISTS chat_rate_limits (
            bucket_key VARCHAR(128) PRIMARY KEY,
            attempts INT NOT NULL DEFAULT 0,
            reset_at DATETIME NOT NULL
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ");
    $pdo->exec("
        CREATE TABLE IF NOT EXISTS chat_poll_votes (
            id BIGINT AUTO_INCREMENT PRIMARY KEY,
            message_id BIGINT NOT NULL,
            user_id BIGINT NOT NULL,
            option_index INT NOT NULL,
            created_at DATETIME NOT NULL,
            UNIQUE KEY uniq_poll_user (message_id, user_id),
            INDEX idx_poll_msg (message_id)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ");
    $pdo->exec("
        CREATE TABLE IF NOT EXISTS chat_room_reads (
            room_id BIGINT NOT NULL,
            user_id BIGINT NOT NULL,
            last_read_message_id BIGINT NOT NULL DEFAULT 0,
            read_at DATETIME NOT NULL,
            PRIMARY KEY (room_id, user_id),
            INDEX idx_room_msg (room_id, last_read_message_id)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ");

    foreach ([
        "ALTER TABLE chat_users ADD COLUMN muted_until DATETIME NULL AFTER device_secret_hash",
        "ALTER TABLE chat_users ADD COLUMN is_blocked TINYINT(1) NOT NULL DEFAULT 0 AFTER muted_until",
        "ALTER TABLE chat_users ADD COLUMN block_reason VARCHAR(255) NULL AFTER is_blocked",
        "ALTER TABLE chat_users ADD COLUMN public_key VARCHAR(128) NULL AFTER muted_until",
        "ALTER TABLE chat_users ADD COLUMN last_seen_at DATETIME NULL AFTER public_key",
        "ALTER TABLE chat_users ADD COLUMN presence_state VARCHAR(16) NOT NULL DEFAULT 'online' AFTER last_seen_at",
        "ALTER TABLE chat_users ADD COLUMN current_activity VARCHAR(120) NULL AFTER last_seen_at",
        "ALTER TABLE chat_users ADD COLUMN current_course VARCHAR(160) NULL AFTER current_activity",
        "ALTER TABLE chat_users ADD COLUMN current_section VARCHAR(120) NULL AFTER current_course",
        "ALTER TABLE chat_users ADD COLUMN prodi VARCHAR(120) NULL AFTER current_section",
        "ALTER TABLE chat_users ADD COLUMN fakultas VARCHAR(120) NULL AFTER prodi",
        "ALTER TABLE chat_users ADD COLUMN semester VARCHAR(32) NULL AFTER fakultas",
        "ALTER TABLE chat_users ADD COLUMN kelas VARCHAR(64) NULL AFTER semester",
        "ALTER TABLE chat_users ADD COLUMN shift VARCHAR(64) NULL AFTER kelas",
        "ALTER TABLE chat_users ADD COLUMN student_status VARCHAR(64) NULL AFTER shift",
        "ALTER TABLE chat_users ADD COLUMN email_masked VARCHAR(120) NULL AFTER student_status",
        "ALTER TABLE chat_users ADD COLUMN phone_masked VARCHAR(48) NULL AFTER email_masked",
        "ALTER TABLE chat_users ADD COLUMN device_model VARCHAR(120) NULL AFTER phone_masked",
        "ALTER TABLE chat_users ADD COLUMN app_version VARCHAR(48) NULL AFTER device_model",
        "ALTER TABLE chat_users ADD COLUMN last_ip VARCHAR(64) NULL AFTER app_version",
        "ALTER TABLE chat_users ADD COLUMN biodata_verified TINYINT(1) NOT NULL DEFAULT 0 AFTER last_ip",
        "ALTER TABLE chat_rooms ADD COLUMN pinned_message_id BIGINT NULL AFTER title",
        "ALTER TABLE chat_rooms ADD COLUMN disappear_seconds INT NULL AFTER pinned_message_id",
        "ALTER TABLE chat_rooms ADD COLUMN slow_mode_seconds INT NOT NULL DEFAULT 0 AFTER disappear_seconds",
        "ALTER TABLE chat_rooms ADD COLUMN announcements_only TINYINT(1) NOT NULL DEFAULT 0 AFTER slow_mode_seconds",
        "ALTER TABLE chat_messages ADD COLUMN reply_to_id BIGINT NULL AFTER sender_id",
        "ALTER TABLE chat_messages ADD COLUMN is_encrypted TINYINT(1) NOT NULL DEFAULT 0 AFTER metadata_json",
        "ALTER TABLE chat_messages ADD COLUMN edited_at DATETIME NULL AFTER is_encrypted",
        "ALTER TABLE chat_messages ADD COLUMN expires_at DATETIME NULL AFTER edited_at",
        "ALTER TABLE chat_messages ADD COLUMN read_at DATETIME NULL AFTER expires_at",
        "ALTER TABLE chat_messages MODIFY COLUMN message_type ENUM('text','api_key_grant','image','poll','document') NOT NULL DEFAULT 'text'",
    ] as $sql) {
        try {
            $pdo->exec($sql);
        } catch (Throwable $ignored) {}
    }

    $stmt = $pdo->query("SELECT id FROM chat_rooms WHERE type = 'group' LIMIT 1");
    if (!$stmt->fetch()) {
        $now = gmdate('Y-m-d H:i:s');
        $ins = $pdo->prepare(
            "INSERT INTO chat_rooms (type, owner_nim, title, last_message_at, created_at, updated_at)
             VALUES ('group', NULL, 'Grup Komunitas The PAMs', ?, ?, ?)"
        );
        $ins->execute([$now, $now, $now]);
    }
}

function issueTokenPair(PDO $pdo, array $user, string $jwtSecret, array $config = []): array {
    $accessToken = createJwt([
        'sub' => (int)$user['id'],
        'nim' => $user['nim'],
        'role' => $user['role'],
    ], $jwtSecret, 900);

    $rawRefresh = bin2hex(random_bytes(32));
    $refreshHash = hash('sha256', $rawRefresh);
    $now = gmdate('Y-m-d H:i:s');
    $expiresAt = gmdate('Y-m-d H:i:s', time() + 86400 * 30);

    $stmt = $pdo->prepare(
        "INSERT INTO chat_refresh_tokens (user_id, token_hash, expires_at, created_at, updated_at)
         VALUES (?, ?, ?, ?, ?)"
    );
    $stmt->execute([(int)$user['id'], $refreshHash, $expiresAt, $now, $now]);

    $realtime = (!empty($config['pusher_key']) && !empty($config['pusher_cluster']))
        ? [
            'provider' => 'pusher',
            'key' => (string)$config['pusher_key'],
            'cluster' => (string)$config['pusher_cluster'],
        ]
        : null;

    return [
        'access_token' => $accessToken,
        'refresh_token' => $rawRefresh,
        'user' => [
            'id' => (int)$user['id'],
            'nim' => $user['nim'],
            'name' => $user['name'],
            'role' => $user['role'],
        ],
        'realtime' => $realtime,
    ];
}

function pusherTrigger(array $config, string $channel, string $event, array $data): void {
    $appId = (string)($config['pusher_app_id'] ?? '');
    $key = (string)($config['pusher_key'] ?? '');
    $secret = (string)($config['pusher_secret'] ?? '');
    $cluster = (string)($config['pusher_cluster'] ?? '');
    if ($appId === '' || $key === '' || $secret === '' || $cluster === '' || !function_exists('curl_init')) {
        return;
    }

    try {
        $bodyJson = json_encode([
            'name' => $event,
            'channel' => $channel,
            'data' => json_encode($data, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES),
        ], JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
        if ($bodyJson === false) {
            return;
        }
        $bodyMd5 = md5($bodyJson);
        $ts = time();
        $qs = "auth_key=$key&auth_timestamp=$ts&auth_version=1.0&body_md5=$bodyMd5";
        $path = "/apps/$appId/events";
        $sig = hash_hmac('sha256', "POST\n$path\n$qs", $secret);
        $url = "https://api-$cluster.pusher.com$path?$qs&auth_signature=$sig";

        $ch = curl_init($url);
        curl_setopt_array($ch, [
            CURLOPT_POST => true,
            CURLOPT_POSTFIELDS => $bodyJson,
            CURLOPT_HTTPHEADER => ['Content-Type: application/json'],
            CURLOPT_CONNECTTIMEOUT => 1,
            CURLOPT_TIMEOUT => 2,
            CURLOPT_RETURNTRANSFER => true,
        ]);
        @curl_exec($ch);
        @curl_close($ch);
    } catch (Throwable $ignored) {}
}

function requireAuth(PDO $pdo, string $jwtSecret): array {
    $token = getBearerToken();
    if ($token === null) {
        jsonError(401, 'UNAUTHORIZED', 'Missing bearer token.');
    }
    $payload = verifyJwt($token, $jwtSecret);
    if ($payload === null || !isset($payload['sub'])) {
        jsonError(401, 'TOKEN_EXPIRED', 'Invalid or expired access token.');
    }
    $stmt = $pdo->prepare('SELECT id, nim, name, role, muted_until, is_blocked, block_reason, public_key FROM chat_users WHERE id = ? LIMIT 1');
    $stmt->execute([(int)$payload['sub']]);
    $user = $stmt->fetch();
    if (!$user) {
        jsonError(401, 'USER_NOT_FOUND', 'User account no longer exists.');
    }
    if ((int)($user['is_blocked'] ?? 0) === 1) {
        $reason = trim((string)($user['block_reason'] ?? ''));
        jsonError(403, 'USER_BLOCKED', $reason !== '' ? $reason : 'Akses Anda ke aplikasi telah diblokir oleh Admin.', [
            'is_blocked' => true,
        ]);
    }
    $upd = $pdo->prepare('UPDATE chat_users SET last_seen_at = ? WHERE id = ?');
    $upd->execute([gmdate('Y-m-d H:i:s'), (int)$user['id']]);
    return $user;
}

function ensureNotMuted(array $user): void {
    $mutedUntil = $user['muted_until'] ?? null;
    if ($mutedUntil !== null && $mutedUntil > gmdate('Y-m-d H:i:s')) {
        jsonError(403, 'USER_MUTED', 'Akun Anda sedang di-mute sementara oleh Admin.', [
            'muted_until' => $mutedUntil,
        ]);
    }
}

function checkRateLimit(PDO $pdo, string $bucket, int $maxAttempts, int $windowSeconds): void {
    $now = gmdate('Y-m-d H:i:s');
    $stmt = $pdo->prepare('SELECT attempts, reset_at FROM chat_rate_limits WHERE bucket_key = ? LIMIT 1');
    $stmt->execute([$bucket]);
    $row = $stmt->fetch();

    if (!$row || $row['reset_at'] <= $now) {
        $resetAt = gmdate('Y-m-d H:i:s', time() + $windowSeconds);
        $up = $pdo->prepare(
            'REPLACE INTO chat_rate_limits (bucket_key, attempts, reset_at) VALUES (?, 1, ?)'
        );
        $up->execute([$bucket, $resetAt]);
        return;
    }

    if ((int)$row['attempts'] >= $maxAttempts) {
        jsonError(429, 'RATE_LIMITED', 'Terlalu cepat mengirim pesan. Tunggu beberapa detik.');
    }

    $inc = $pdo->prepare('UPDATE chat_rate_limits SET attempts = attempts + 1 WHERE bucket_key = ?');
    $inc->execute([$bucket]);
}

function trimOrNull($value, int $maxLen): ?string {
    if ($value === null) {
        return null;
    }
    $s = trim((string)$value);
    if ($s === '') {
        return null;
    }
    return substr($s, 0, $maxLen);
}

function maskEmail(?string $email): ?string {
    $email = trim((string)$email);
    if ($email === '' || !str_contains($email, '@')) {
        return null;
    }
    [$local, $domain] = explode('@', $email, 2);
    if ($local === '' || $domain === '') {
        return null;
    }
    $prefixLen = strlen($local) <= 2 ? 1 : 2;
    $masked = substr($local, 0, $prefixLen) . '***@' . $domain;
    return substr($masked, 0, 120);
}

function maskPhone(?string $phone): ?string {
    $digits = preg_replace('/\D+/', '', (string)$phone);
    if ($digits === null || strlen($digits) < 6) {
        return null;
    }
    $masked = substr($digits, 0, 4) . '****' . substr($digits, -3);
    return substr($masked, 0, 48);
}

function logAdminAudit(PDO $pdo, int $adminId, ?int $targetUserId, string $action, ?string $details = null): void {
    try {
        $stmt = $pdo->prepare(
            'INSERT INTO chat_admin_audit_logs (admin_id, target_user_id, action, details, ip, created_at)
             VALUES (?, ?, ?, ?, ?, ?)'
        );
        $stmt->execute([
            $adminId,
            $targetUserId,
            substr($action, 0, 64),
            $details !== null ? substr($details, 0, 255) : null,
            trimOrNull(getClientIp(), 64),
            gmdate('Y-m-d H:i:s'),
        ]);
    } catch (Throwable $ignored) {}
}

function unlinkMediaFromMetadata(?string $metadataJson, string $uploadDir): void {
    if ($metadataJson === null || $metadataJson === '') {
        return;
    }
    $meta = json_decode($metadataJson, true);
    if (!is_array($meta) || empty($meta['filename'])) {
        return;
    }
    $filename = basename((string)$meta['filename']);
    if (preg_match('/^[a-f0-9]{32}\.(?:jpg|png|webp|pdf|doc|docx|xls|xlsx|ppt|pptx|txt|zip)$/', $filename)) {
        $path = $uploadDir . '/' . $filename;
        if (is_file($path)) {
            @unlink($path);
        }
    }
}

function enforceMediaStorageQuota(string $uploadDir, int $maxBytes = 524288000, int $maxAgeSeconds = 2592000): void {
    if (!is_dir($uploadDir)) {
        return;
    }
    $files = glob($uploadDir . '/*.*') ?: [];
    $now = time();
    $kept = [];
    $totalSize = 0;

    foreach ($files as $file) {
        if (!is_file($file)) {
            continue;
        }
        $mtime = @filemtime($file) ?: $now;
        if (($now - $mtime) > $maxAgeSeconds) {
            @unlink($file);
            continue;
        }
        $size = @filesize($file) ?: 0;
        $totalSize += $size;
        $kept[] = ['path' => $file, 'mtime' => $mtime, 'size' => $size];
    }

    if ($totalSize <= $maxBytes) {
        return;
    }

    usort($kept, static fn(array $a, array $b): int => $a['mtime'] <=> $b['mtime']);
    $targetBytes = (int)($maxBytes * 0.9);
    foreach ($kept as $item) {
        if ($totalSize <= $targetBytes) {
            break;
        }
        if (@unlink($item['path'])) {
            $totalSize -= $item['size'];
        }
    }
}

function compressTo720p(string $tmpPath, string $mime, string $uploadDir): array {
    if (!function_exists('imagecreatetruecolor')) {
        $ext = match ($mime) {
            'image/png' => 'png',
            'image/webp' => 'webp',
            default => 'jpg',
        };
        $filename = bin2hex(random_bytes(16)) . '.' . $ext;
        if (!move_uploaded_file($tmpPath, $uploadDir . '/' . $filename)) {
            jsonError(500, 'UPLOAD_FAILED', 'Failed to store uploaded image.');
        }
        return ['filename' => $filename, 'mime' => $mime];
    }

    $src = match ($mime) {
        'image/png' => @imagecreatefrompng($tmpPath),
        'image/webp' => function_exists('imagecreatefromwebp') ? @imagecreatefromwebp($tmpPath) : false,
        default => @imagecreatefromjpeg($tmpPath),
    };
    if (!$src) {
        jsonError(400, 'INVALID_IMAGE', 'Corrupted or unreadable image file.');
    }

    $origW = imagesx($src);
    $origH = imagesy($src);
    $maxLong = 1280;
    $maxShort = 720;

    $longSide = max($origW, $origH);
    $shortSide = min($origW, $origH);
    $scale = 1.0;
    if ($longSide > $maxLong) {
        $scale = min($scale, $maxLong / $longSide);
    }
    if ($shortSide > $maxShort) {
        $scale = min($scale, $maxShort / $shortSide);
    }

    $newW = max(1, (int)round($origW * $scale));
    $newH = max(1, (int)round($origH * $scale));

    $dst = imagecreatetruecolor($newW, $newH);
    imagealphablending($dst, false);
    imagesavealpha($dst, true);
    imagecopyresampled($dst, $src, 0, 0, 0, 0, $newW, $newH, $origW, $origH);
    imagedestroy($src);

    if (function_exists('imagewebp')) {
        $filename = bin2hex(random_bytes(16)) . '.webp';
        $ok = imagewebp($dst, $uploadDir . '/' . $filename, 72);
        $outMime = 'image/webp';
    } else {
        $filename = bin2hex(random_bytes(16)) . '.jpg';
        $ok = imagejpeg($dst, $uploadDir . '/' . $filename, 72);
        $outMime = 'image/jpeg';
    }
    imagedestroy($dst);

    if (!$ok) {
        jsonError(500, 'COMPRESS_FAILED', 'Failed to compress image.');
    }
    return ['filename' => $filename, 'mime' => $outMime];
}

function purgeExpiredMessages(PDO $pdo, int $roomId, string $uploadDir): void {
    $now = gmdate('Y-m-d H:i:s');
    $sel = $pdo->prepare(
        "SELECT id, message_type, metadata_json FROM chat_messages
         WHERE room_id = ? AND is_deleted = 0 AND expires_at IS NOT NULL AND expires_at <= ?"
    );
    $sel->execute([$roomId, $now]);
    $expired = $sel->fetchAll();
    if (!$expired) {
        return;
    }
    foreach ($expired as $row) {
        if (in_array($row['message_type'], ['image', 'document'], true)) {
            unlinkMediaFromMetadata($row['metadata_json'], $uploadDir);
        }
    }
    $upd = $pdo->prepare(
        "UPDATE chat_messages SET is_deleted = 1, updated_at = ?
         WHERE room_id = ? AND is_deleted = 0 AND expires_at IS NOT NULL AND expires_at <= ?"
    );
    $upd->execute([$now, $roomId, $now]);
}

function attachReactionsToMessages(PDO $pdo, array $rows): array {
    if (empty($rows)) {
        return $rows;
    }
    $ids = array_map(static fn(array $r): int => (int)$r['id'], $rows);
    $placeholders = implode(',', array_fill(0, count($ids), '?'));
    $stmt = $pdo->prepare(
        "SELECT message_id, emoji, COUNT(*) AS cnt FROM chat_reactions WHERE message_id IN ($placeholders) GROUP BY message_id, emoji"
    );
    $stmt->execute($ids);
    $byMsg = [];
    foreach ($stmt->fetchAll() as $r) {
        $mid = (int)$r['message_id'];
        $byMsg[$mid][$r['emoji']] = (int)$r['cnt'];
    }
    foreach ($rows as &$row) {
        $mid = (int)$row['id'];
        $row['reactions'] = $byMsg[$mid] ?? (object)[];
    }
    return $rows;
}

function attachPollVotesToMessages(PDO $pdo, array $rows, int $currentUserId): array {
    $pollIds = [];
    foreach ($rows as $row) {
        if (($row['message_type'] ?? '') === 'poll') {
            $pollIds[] = (int)$row['id'];
        }
    }
    if (empty($pollIds)) {
        return $rows;
    }
    $placeholders = implode(',', array_fill(0, count($pollIds), '?'));
    $stmt = $pdo->prepare(
        "SELECT message_id, option_index, user_id FROM chat_poll_votes WHERE message_id IN ($placeholders)"
    );
    $stmt->execute($pollIds);
    $votesByMsg = [];
    foreach ($stmt->fetchAll() as $v) {
        $votesByMsg[(int)$v['message_id']][] = $v;
    }
    foreach ($rows as &$row) {
        if (($row['message_type'] ?? '') !== 'poll') {
            continue;
        }
        $mid = (int)$row['id'];
        $meta = is_string($row['metadata_json'] ?? null)
            ? json_decode($row['metadata_json'], true)
            : null;
        $optCount = is_array($meta['options'] ?? null) ? count($meta['options']) : 0;
        $counts = $optCount > 0 ? array_fill(0, $optCount, 0) : [];
        $myVote = null;
        foreach ($votesByMsg[$mid] ?? [] as $v) {
            $idx = (int)$v['option_index'];
            if ($idx >= 0 && $idx < $optCount) {
                $counts[$idx]++;
            }
            if ((int)$v['user_id'] === $currentUserId) {
                $myVote = $idx;
            }
        }
        $row['poll_votes'] = ['counts' => $counts, 'my_vote' => $myVote];
    }
    return $rows;
}

function enforceRoomSendPolicy(PDO $pdo, array $room, array $user): void {
    if (($user['role'] ?? 'user') === 'admin') {
        return;
    }
    if ((int)($room['announcements_only'] ?? 0) === 1) {
        jsonError(403, 'ANNOUNCEMENTS_ONLY', 'Hanya Admin yang dapat mengirim pesan saat Mode Pengumuman aktif.');
    }
    $slowSeconds = (int)($room['slow_mode_seconds'] ?? 0);
    if ($slowSeconds > 0) {
        $stmt = $pdo->prepare(
            'SELECT created_at FROM chat_messages WHERE room_id = ? AND sender_id = ? AND is_deleted = 0 ORDER BY id DESC LIMIT 1'
        );
        $stmt->execute([(int)$room['id'], (int)$user['id']]);
        $lastCreatedAt = $stmt->fetchColumn();
        if (is_string($lastCreatedAt) && $lastCreatedAt !== '') {
            $elapsed = time() - strtotime($lastCreatedAt . ' UTC');
            if ($elapsed < $slowSeconds) {
                $retryAfter = $slowSeconds - $elapsed;
                jsonError(429, 'SLOW_MODE', "Slow Mode aktif. Tunggu {$retryAfter} detik lagi.", ['retry_after' => $retryAfter]);
            }
        }
    }
}

try {
    $pdo = connectDb($config);
    ensureSchema($pdo);
} catch (Throwable $e) {
    jsonError(500, 'DB_ERROR', 'Database connection failed.');
}

$method = $_SERVER['REQUEST_METHOD'] ?? 'GET';
$uriPath = parse_url($_SERVER['REQUEST_URI'] ?? '/', PHP_URL_PATH) ?: '/';
if (str_starts_with($uriPath, '/chat-api')) {
    $uriPath = substr($uriPath, strlen('/chat-api')) ?: '/';
}
$path = '/' . trim($uriPath, '/');

if ($method === 'GET' && $path === '/health') {
    jsonResponse(200, ['status' => 'ok', 'service' => 'thepams-chat', 'db' => 'ok']);
}

if ($method === 'POST' && $path === '/api/v1/auth/session') {
    $body = getJsonBody();
    $nim = trim((string)($body['nim'] ?? ''));
    $name = trim((string)($body['name'] ?? ''));
    $deviceSecret = (string)($body['device_secret'] ?? '');
    $publicKey = isset($body['public_key']) ? trim((string)$body['public_key']) : null;
    if ($publicKey === '') {
        $publicKey = null;
    }

    if ($nim === '' || strlen($nim) > 64 || $name === '' || strlen($deviceSecret) < 16) {
        jsonError(400, 'INVALID_INPUT', 'NIM, name, and device_secret (min 16 chars) are required.');
    }

    $now = gmdate('Y-m-d H:i:s');
    $profile = is_array($body['profile'] ?? null) ? $body['profile'] : [];
    $device = is_array($body['device'] ?? null) ? $body['device'] : [];

    $prodi = trimOrNull($profile['prodi'] ?? null, 120);
    $fakultas = trimOrNull($profile['fakultas'] ?? null, 120);
    $semester = trimOrNull($profile['semester'] ?? null, 32);
    $kelas = trimOrNull($profile['kelas'] ?? null, 64);
    $shift = trimOrNull($profile['shift'] ?? null, 64);
    $studentStatus = trimOrNull($profile['student_status'] ?? null, 64);
    $emailMasked = maskEmail(isset($profile['email']) ? (string)$profile['email'] : null);
    $phoneMasked = maskPhone(isset($profile['phone']) ? (string)$profile['phone'] : null);
    $biodataVerified = ($prodi !== null || $kelas !== null || $studentStatus !== null) ? 1 : null;

    $deviceModel = trimOrNull($device['device_model'] ?? null, 120);
    $appVersion = trimOrNull($device['app_version'] ?? null, 48);
    $lastIp = trimOrNull(getClientIp(), 64);

    $stmt = $pdo->prepare('SELECT id, nim, name, role, device_secret_hash, is_blocked, block_reason FROM chat_users WHERE nim = ? LIMIT 1');
    $stmt->execute([$nim]);
    $user = $stmt->fetch();

    if (!$user) {
        $hash = password_hash($deviceSecret, PASSWORD_BCRYPT, ['cost' => 12]);
        $ins = $pdo->prepare(
            "INSERT INTO chat_users (nim, name, role, device_secret_hash, public_key, last_seen_at, prodi, fakultas, semester, kelas, shift, student_status, email_masked, phone_masked, device_model, app_version, last_ip, biodata_verified, created_at, updated_at)
             VALUES (?, ?, 'user', ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)"
        );
        $ins->execute([
            $nim,
            $name,
            $hash,
            $publicKey,
            $now,
            $prodi,
            $fakultas,
            $semester,
            $kelas,
            $shift,
            $studentStatus,
            $emailMasked,
            $phoneMasked,
            $deviceModel,
            $appVersion,
            $lastIp,
            $biodataVerified ?? 0,
            $now,
            $now,
        ]);
        $userId = (int)$pdo->lastInsertId();
        $user = ['id' => $userId, 'nim' => $nim, 'name' => $name, 'role' => 'user'];
    } else {
        if ((int)($user['is_blocked'] ?? 0) === 1) {
            $reason = trim((string)($user['block_reason'] ?? ''));
            jsonError(403, 'USER_BLOCKED', $reason !== '' ? $reason : 'Akses Anda ke aplikasi telah diblokir oleh Admin.', [
                'is_blocked' => true,
            ]);
        }
        if (!password_verify($deviceSecret, $user['device_secret_hash'])) {
            $storedNorm = strtolower(preg_replace('/\s+/', ' ', trim((string)($user['name'] ?? ''))));
            $incomingNorm = strtolower(preg_replace('/\s+/', ' ', trim($name)));
            $canAutoRebind = (($user['role'] ?? 'user') !== 'admin')
                && $storedNorm !== ''
                && $incomingNorm === $storedNorm;
            if (!$canAutoRebind) {
                jsonError(403, 'DEVICE_MISMATCH', 'Perangkat tidak cocok dengan NIM ini. Silakan hubungi Admin untuk reset perangkat.');
            }
            checkRateLimit($pdo, 'rebind:' . $nim, 3, 86400);
            $newHash = password_hash($deviceSecret, PASSWORD_BCRYPT, ['cost' => 12]);
            $pdo->prepare('UPDATE chat_users SET device_secret_hash = ?, updated_at = ? WHERE id = ?')
                ->execute([$newHash, $now, (int)$user['id']]);
            $pdo->prepare('UPDATE chat_refresh_tokens SET revoked_at = ? WHERE user_id = ? AND revoked_at IS NULL')
                ->execute([$now, (int)$user['id']]);
            $pdo->prepare('INSERT INTO chat_admin_audit_logs (admin_id, target_user_id, action, details, ip, created_at) VALUES (?, ?, ?, ?, ?, ?)')
                ->execute([
                    (int)$user['id'],
                    (int)$user['id'],
                    'device_rebind',
                    'Auto re-bind after reinstall/device change',
                    $lastIp,
                    $now,
                ]);
        }
        $upd = $pdo->prepare(
            'UPDATE chat_users
             SET name = ?,
                 public_key = COALESCE(?, public_key),
                 last_seen_at = ?,
                 prodi = COALESCE(?, prodi),
                 fakultas = COALESCE(?, fakultas),
                 semester = COALESCE(?, semester),
                 kelas = COALESCE(?, kelas),
                 shift = COALESCE(?, shift),
                 student_status = COALESCE(?, student_status),
                 email_masked = COALESCE(?, email_masked),
                 phone_masked = COALESCE(?, phone_masked),
                 device_model = COALESCE(?, device_model),
                 app_version = COALESCE(?, app_version),
                 last_ip = COALESCE(?, last_ip),
                 biodata_verified = COALESCE(?, biodata_verified),
                 updated_at = ?
             WHERE id = ?'
        );
        $upd->execute([
            $name,
            $publicKey,
            $now,
            $prodi,
            $fakultas,
            $semester,
            $kelas,
            $shift,
            $studentStatus,
            $emailMasked,
            $phoneMasked,
            $deviceModel,
            $appVersion,
            $lastIp,
            $biodataVerified,
            $now,
            (int)$user['id'],
        ]);
        $user['name'] = $name;
    }

    $dmStmt = $pdo->prepare("SELECT id FROM chat_rooms WHERE type = 'dm' AND owner_nim = ? LIMIT 1");
    $dmStmt->execute([$nim]);
    if (!$dmStmt->fetch()) {
        $dmIns = $pdo->prepare(
            "INSERT INTO chat_rooms (type, owner_nim, title, last_message_at, created_at, updated_at)
             VALUES ('dm', ?, ?, ?, ?, ?)"
        );
        $dmIns->execute([$nim, "Chat Admin ($name)", $now, $now, $now]);
    }

    jsonResponse(200, issueTokenPair($pdo, $user, $config['jwt_secret'], $config));
}

if ($method === 'POST' && $path === '/api/v1/auth/refresh') {
    $body = getJsonBody();
    $rawRefresh = (string)($body['refresh_token'] ?? '');
    if ($rawRefresh === '') {
        jsonError(400, 'INVALID_INPUT', 'refresh_token is required.');
    }
    $hash = hash('sha256', $rawRefresh);
    $stmt = $pdo->prepare(
        'SELECT id, user_id, expires_at, revoked_at FROM chat_refresh_tokens WHERE token_hash = ? LIMIT 1'
    );
    $stmt->execute([$hash]);
    $row = $stmt->fetch();
    $now = gmdate('Y-m-d H:i:s');

    if (!$row || $row['revoked_at'] !== null || $row['expires_at'] <= $now) {
        jsonError(401, 'INVALID_REFRESH', 'Refresh token is invalid or expired.');
    }

    $rev = $pdo->prepare('UPDATE chat_refresh_tokens SET revoked_at = ?, updated_at = ? WHERE id = ?');
    $rev->execute([$now, $now, (int)$row['id']]);

    $uStmt = $pdo->prepare('SELECT id, nim, name, role FROM chat_users WHERE id = ? LIMIT 1');
    $uStmt->execute([(int)$row['user_id']]);
    $user = $uStmt->fetch();
    if (!$user) {
        jsonError(401, 'USER_NOT_FOUND', 'User not found.');
    }

    jsonResponse(200, issueTokenPair($pdo, $user, $config['jwt_secret'], $config));
}

if ($method === 'POST' && $path === '/api/v1/auth/admin-elevate') {
    $user = requireAuth($pdo, $config['jwt_secret']);
    checkRateLimit($pdo, 'admin_elevate_' . getClientIp() . '_' . $user['id'], 5, 900);

    $body = getJsonBody();
    $passphrase = (string)($body['passphrase'] ?? '');
    if ($passphrase === '' || !verifyAdminPassphrase($passphrase, $config['admin_passphrase_hash'])) {
        jsonError(403, 'INVALID_PASSPHRASE', 'Admin passphrase is incorrect.');
    }

    $now = gmdate('Y-m-d H:i:s');
    $upd = $pdo->prepare("UPDATE chat_users SET role = 'admin', updated_at = ? WHERE id = ?");
    $upd->execute([$now, (int)$user['id']]);
    $user['role'] = 'admin';

    jsonResponse(200, issueTokenPair($pdo, $user, $config['jwt_secret'], $config));
}

if ($method === 'POST' && $path === '/api/v1/auth/admin-demote') {
    $user = requireAuth($pdo, $config['jwt_secret']);
    $now = gmdate('Y-m-d H:i:s');
    $upd = $pdo->prepare("UPDATE chat_users SET role = 'user', updated_at = ? WHERE id = ?");
    $upd->execute([$now, (int)$user['id']]);
    $user['role'] = 'user';

    jsonResponse(200, issueTokenPair($pdo, $user, $config['jwt_secret'], $config));
}

if ($method === 'POST' && $path === '/api/v1/realtime/auth') {
    $user = requireAuth($pdo, $config['jwt_secret']);
    $key = (string)($config['pusher_key'] ?? '');
    $secret = (string)($config['pusher_secret'] ?? '');
    if ($key === '' || $secret === '') {
        jsonError(503, 'REALTIME_UNAVAILABLE', 'Realtime service is not configured.');
    }
    $body = getJsonBody();
    $socketId = trim((string)($body['socket_id'] ?? ''));
    $channelName = trim((string)($body['channel_name'] ?? ''));
    if ($socketId === '' || $channelName === '') {
        jsonError(400, 'INVALID_INPUT', 'socket_id and channel_name are required.');
    }
    if (preg_match('/^private-room-(\d+)$/', $channelName, $cm)) {
        $rStmt = $pdo->prepare('SELECT id, type, owner_nim FROM chat_rooms WHERE id = ? LIMIT 1');
        $rStmt->execute([(int)$cm[1]]);
        $room = $rStmt->fetch();
        if (!$room || ($room['type'] === 'dm' && $room['owner_nim'] !== $user['nim'] && $user['role'] !== 'admin')) {
            jsonError(403, 'FORBIDDEN', 'You do not have access to this channel.');
        }
    } elseif ($channelName === 'private-inbox-admin') {
        if ($user['role'] !== 'admin') {
            jsonError(403, 'FORBIDDEN', 'Admin only channel.');
        }
    } else {
        jsonError(403, 'FORBIDDEN', 'Unsupported channel.');
    }

    $sig = hash_hmac('sha256', "$socketId:$channelName", $secret);
    jsonResponse(200, ['auth' => "$key:$sig"]);
}

if ($method === 'GET' && $path === '/api/v1/rooms') {
    $user = requireAuth($pdo, $config['jwt_secret']);

    $adminStmt = $pdo->query("SELECT public_key, last_seen_at FROM chat_users WHERE role = 'admin' AND public_key IS NOT NULL ORDER BY last_seen_at DESC LIMIT 1");
    $adminInfo = $adminStmt->fetch() ?: ['public_key' => null, 'last_seen_at' => null];

    if ($user['role'] === 'admin') {
        $stmt = $pdo->prepare("
            SELECT r.id, r.type, r.owner_nim, r.title, r.pinned_message_id, r.disappear_seconds, r.slow_mode_seconds, r.announcements_only, r.last_message_at,
                   u.name AS owner_name, u.public_key AS peer_public_key, u.last_seen_at AS peer_last_seen_at,
                   pm.content AS pinned_message_content,
                   (SELECT m.content FROM chat_messages m
                    WHERE m.room_id = r.id AND m.is_deleted = 0
                    ORDER BY m.id DESC LIMIT 1) AS last_message_preview,
                   (SELECT m.id FROM chat_messages m
                    WHERE m.room_id = r.id AND m.is_deleted = 0
                    ORDER BY m.id DESC LIMIT 1) AS last_message_id,
                   (SELECT m.sender_id FROM chat_messages m
                    WHERE m.room_id = r.id AND m.is_deleted = 0
                    ORDER BY m.id DESC LIMIT 1) AS last_sender_id,
                   (SELECT u2.name FROM chat_messages m
                    JOIN chat_users u2 ON u2.id = m.sender_id
                    WHERE m.room_id = r.id AND m.is_deleted = 0
                    ORDER BY m.id DESC LIMIT 1) AS last_sender_name,
                   (SELECT m.message_type FROM chat_messages m
                    WHERE m.room_id = r.id AND m.is_deleted = 0
                    ORDER BY m.id DESC LIMIT 1) AS last_message_type,
                   (SELECT COUNT(*) FROM chat_messages um
                    WHERE um.room_id = r.id AND um.is_deleted = 0 AND um.sender_id != ?
                      AND um.id > COALESCE((SELECT rr.last_read_message_id FROM chat_room_reads rr WHERE rr.room_id = r.id AND rr.user_id = ? LIMIT 1), 0)) AS unread_count
            FROM chat_rooms r
            LEFT JOIN chat_users u ON u.nim = r.owner_nim
            LEFT JOIN chat_messages pm ON pm.id = r.pinned_message_id AND pm.is_deleted = 0
            ORDER BY CASE WHEN r.type = 'group' THEN 0 ELSE 1 END, r.last_message_at DESC, r.id ASC
        ");
        $stmt->execute([(int)$user['id'], (int)$user['id']]);
        $rooms = $stmt->fetchAll();
    } else {
        $stmt = $pdo->prepare("
            SELECT r.id, r.type, r.owner_nim, r.title, r.pinned_message_id, r.disappear_seconds, r.slow_mode_seconds, r.announcements_only, r.last_message_at,
                   u.name AS owner_name,
                   pm.content AS pinned_message_content,
                   (SELECT m.content FROM chat_messages m
                    WHERE m.room_id = r.id AND m.is_deleted = 0
                    ORDER BY m.id DESC LIMIT 1) AS last_message_preview,
                   (SELECT m.id FROM chat_messages m
                    WHERE m.room_id = r.id AND m.is_deleted = 0
                    ORDER BY m.id DESC LIMIT 1) AS last_message_id,
                   (SELECT m.sender_id FROM chat_messages m
                    WHERE m.room_id = r.id AND m.is_deleted = 0
                    ORDER BY m.id DESC LIMIT 1) AS last_sender_id,
                   (SELECT u2.name FROM chat_messages m
                    JOIN chat_users u2 ON u2.id = m.sender_id
                    WHERE m.room_id = r.id AND m.is_deleted = 0
                    ORDER BY m.id DESC LIMIT 1) AS last_sender_name,
                   (SELECT m.message_type FROM chat_messages m
                    WHERE m.room_id = r.id AND m.is_deleted = 0
                    ORDER BY m.id DESC LIMIT 1) AS last_message_type,
                   (SELECT COUNT(*) FROM chat_messages um
                    WHERE um.room_id = r.id AND um.is_deleted = 0 AND um.sender_id != ?
                      AND um.id > COALESCE((SELECT rr.last_read_message_id FROM chat_room_reads rr WHERE rr.room_id = r.id AND rr.user_id = ? LIMIT 1), 0)) AS unread_count
            FROM chat_rooms r
            LEFT JOIN chat_users u ON u.nim = r.owner_nim
            LEFT JOIN chat_messages pm ON pm.id = r.pinned_message_id AND pm.is_deleted = 0
            WHERE r.type = 'group' OR r.owner_nim = ?
            ORDER BY CASE WHEN r.type = 'group' THEN 0 ELSE 1 END, r.id ASC
        ");
        $stmt->execute([(int)$user['id'], (int)$user['id'], $user['nim']]);
        $rooms = $stmt->fetchAll();
    }

    foreach ($rooms as &$r) {
        $r['id'] = (int)$r['id'];
        $r['pinned_message_id'] = $r['pinned_message_id'] !== null ? (int)$r['pinned_message_id'] : null;
        $r['disappear_seconds'] = $r['disappear_seconds'] !== null ? (int)$r['disappear_seconds'] : null;
        $r['slow_mode_seconds'] = (int)($r['slow_mode_seconds'] ?? 0);
        $r['announcements_only'] = (bool)((int)($r['announcements_only'] ?? 0));
        $r['last_message_id'] = $r['last_message_id'] !== null ? (int)$r['last_message_id'] : null;
        $r['last_sender_id'] = $r['last_sender_id'] !== null ? (int)$r['last_sender_id'] : null;
        $r['unread_count'] = (int)($r['unread_count'] ?? 0);
        if ($user['role'] !== 'admin' && $r['type'] === 'dm') {
            $r['peer_public_key'] = $adminInfo['public_key'];
            $r['peer_last_seen_at'] = $adminInfo['last_seen_at'];
        }
    }
    unset($r);

    jsonResponse(200, ['rooms' => $rooms]);
}

if ($method === 'POST' && preg_match('#^/api/v1/rooms/(\d+)/settings$#', $path, $m)) {
    $roomId = (int)$m[1];
    $user = requireAuth($pdo, $config['jwt_secret']);
    if ($user['role'] !== 'admin') {
        jsonError(403, 'FORBIDDEN', 'Hanya Admin yang dapat mengubah pengaturan grup.');
    }
    $rStmt = $pdo->prepare('SELECT id, slow_mode_seconds, announcements_only FROM chat_rooms WHERE id = ? LIMIT 1');
    $rStmt->execute([$roomId]);
    $room = $rStmt->fetch();
    if (!$room) {
        jsonError(404, 'ROOM_NOT_FOUND', 'Chat room not found.');
    }
    $body = getJsonBody();
    $slow = array_key_exists('slow_mode_seconds', $body)
        ? (int)$body['slow_mode_seconds']
        : (int)($room['slow_mode_seconds'] ?? 0);
    if (!in_array($slow, [0, 5, 15, 30, 60], true)) {
        $slow = 0;
    }
    $ann = array_key_exists('announcements_only', $body)
        ? (!empty($body['announcements_only']) ? 1 : 0)
        : (int)($room['announcements_only'] ?? 0);

    $upd = $pdo->prepare('UPDATE chat_rooms SET slow_mode_seconds = ?, announcements_only = ?, updated_at = ? WHERE id = ?');
    $upd->execute([$slow, $ann, gmdate('Y-m-d H:i:s'), $roomId]);
    pusherTrigger($config, "private-room-$roomId", 'room.updated', [
        'action' => 'settings',
        'room_id' => $roomId,
        'slow_mode_seconds' => $slow,
        'announcements_only' => (bool)$ann,
    ]);
    jsonResponse(200, [
        'room_id' => $roomId,
        'slow_mode_seconds' => $slow,
        'announcements_only' => (bool)$ann,
    ]);
}

if ($method === 'GET' && preg_match('#^/api/v1/rooms/(\d+)/mentionables$#', $path, $m)) {
    $roomId = (int)$m[1];
    $user = requireAuth($pdo, $config['jwt_secret']);
    $rStmt = $pdo->prepare('SELECT id, type FROM chat_rooms WHERE id = ? LIMIT 1');
    $rStmt->execute([$roomId]);
    $room = $rStmt->fetch();
    if (!$room) {
        jsonError(404, 'ROOM_NOT_FOUND', 'Chat room not found.');
    }
    if ($room['type'] !== 'group') {
        jsonResponse(200, ['users' => []]);
    }

    $q = trim((string)($_GET['q'] ?? ''));
    if ($q !== '') {
        $like = '%' . $q . '%';
        $uStmt = $pdo->prepare(
            'SELECT id, nim, name, role, last_seen_at, presence_state
             FROM chat_users
             WHERE is_blocked = 0 AND id != ? AND (name LIKE ? OR nim LIKE ?)
             ORDER BY last_seen_at DESC, id DESC
             LIMIT 15'
        );
        $uStmt->execute([(int)$user['id'], $like, $like]);
    } else {
        $uStmt = $pdo->prepare(
            'SELECT id, nim, name, role, last_seen_at, presence_state
             FROM chat_users
             WHERE is_blocked = 0 AND id != ?
             ORDER BY last_seen_at DESC, id DESC
             LIMIT 15'
        );
        $uStmt->execute([(int)$user['id']]);
    }

    $onlineCutoff = gmdate('Y-m-d H:i:s', time() - 90);
    $users = [];
    foreach ($uStmt->fetchAll() as $r) {
        $lastSeen = $r['last_seen_at'] ?? null;
        $state = (string)($r['presence_state'] ?? 'online');
        $users[] = [
            'id' => (int)$r['id'],
            'nim' => (string)$r['nim'],
            'name' => (string)$r['name'],
            'role' => (string)$r['role'],
            'is_online' => $lastSeen !== null && $lastSeen >= $onlineCutoff && $state === 'online',
        ];
    }
    jsonResponse(200, ['users' => $users]);
}

if (preg_match('#^/api/v1/rooms/(\d+)/messages$#', $path, $m)) {
    $roomId = (int)$m[1];
    $user = requireAuth($pdo, $config['jwt_secret']);

    $rStmt = $pdo->prepare('SELECT id, type, owner_nim, disappear_seconds, slow_mode_seconds, announcements_only FROM chat_rooms WHERE id = ? LIMIT 1');
    $rStmt->execute([$roomId]);
    $room = $rStmt->fetch();
    if (!$room) {
        jsonError(404, 'ROOM_NOT_FOUND', 'Chat room not found.');
    }
    if ($room['type'] === 'dm' && $room['owner_nim'] !== $user['nim'] && $user['role'] !== 'admin') {
        jsonError(403, 'FORBIDDEN', 'You do not have access to this room.');
    }

    if ($method === 'GET') {
        purgeExpiredMessages($pdo, $roomId, $uploadDir);
        $limit = min(50, max(1, (int)($_GET['limit'] ?? 30)));
        $afterId = isset($_GET['after_id']) ? (int)$_GET['after_id'] : null;
        $beforeId = isset($_GET['before_id']) ? (int)$_GET['before_id'] : null;
        $query = trim((string)($_GET['q'] ?? ''));

        $isAdmin = ($user['role'] === 'admin');
        $deletedFilter = $isAdmin ? '' : ' AND m.is_deleted = 0';
        $replyJoinFilter = $isAdmin ? '' : ' AND rm.is_deleted = 0';

        $baseSelect = "
            SELECT m.id, m.room_id, m.sender_id, m.reply_to_id, m.content, m.message_type,
                   m.metadata_json, m.is_encrypted, m.edited_at, m.expires_at, m.read_at,
                   m.is_deleted, m.created_at,
                   u.nim AS sender_nim, u.name AS sender_name, u.role AS sender_role,
                   rm.content AS reply_to_content, ru.name AS reply_to_sender_name,
                   (SELECT COUNT(*) FROM chat_room_reads rr
                    WHERE rr.room_id = m.room_id AND rr.user_id != m.sender_id AND rr.last_read_message_id >= m.id) AS read_count
            FROM chat_messages m
            JOIN chat_users u ON u.id = m.sender_id
            LEFT JOIN chat_messages rm ON rm.id = m.reply_to_id$replyJoinFilter
            LEFT JOIN chat_users ru ON ru.id = rm.sender_id
        ";

        if ($query !== '') {
            $stmt = $pdo->prepare(
                $baseSelect . " WHERE m.room_id = ?$deletedFilter AND m.is_encrypted = 0 AND m.content LIKE ? ORDER BY m.id DESC LIMIT ?"
            );
            $stmt->execute([$roomId, '%' . $query . '%', $limit]);
            $rows = array_reverse($stmt->fetchAll());
        } elseif ($afterId !== null) {
            $stmt = $pdo->prepare(
                $baseSelect . " WHERE m.room_id = ?$deletedFilter AND m.id > ? ORDER BY m.id ASC LIMIT ?"
            );
            $stmt->execute([$roomId, $afterId, $limit]);
            $rows = $stmt->fetchAll();
        } elseif ($beforeId !== null) {
            $stmt = $pdo->prepare(
                $baseSelect . " WHERE m.room_id = ?$deletedFilter AND m.id < ? ORDER BY m.id DESC LIMIT ?"
            );
            $stmt->execute([$roomId, $beforeId, $limit]);
            $rows = array_reverse($stmt->fetchAll());
        } else {
            $stmt = $pdo->prepare(
                $baseSelect . " WHERE m.room_id = ?$deletedFilter ORDER BY m.id DESC LIMIT ?"
            );
            $stmt->execute([$roomId, $limit]);
            $rows = array_reverse($stmt->fetchAll());
        }

        $rows = attachReactionsToMessages($pdo, $rows);
        $rows = attachPollVotesToMessages($pdo, $rows, (int)$user['id']);
        foreach ($rows as &$row) {
            $row['id'] = (int)$row['id'];
            $row['room_id'] = (int)$row['room_id'];
            $row['sender_id'] = (int)$row['sender_id'];
            $row['reply_to_id'] = $row['reply_to_id'] !== null ? (int)$row['reply_to_id'] : null;
            $row['is_encrypted'] = (int)$row['is_encrypted'];
            $row['is_deleted'] = (int)$row['is_deleted'];
            $row['read_count'] = (int)($row['read_count'] ?? 0);
        }
        unset($row);

        $cutoffTyping = gmdate('Y-m-d H:i:s', time() - 6);
        $tStmt = $pdo->prepare(
            'SELECT user_name FROM chat_typing WHERE room_id = ? AND user_id != ? AND updated_at >= ?'
        );
        $tStmt->execute([$roomId, (int)$user['id'], $cutoffTyping]);
        $typingUsers = array_map(static fn(array $r): string => (string)$r['user_name'], $tStmt->fetchAll());

        jsonResponse(200, ['messages' => $rows, 'typing_users' => $typingUsers]);
    }

    if ($method === 'POST') {
        ensureNotMuted($user);
        enforceRoomSendPolicy($pdo, $room, $user);
        checkRateLimit($pdo, 'msg_text_' . $user['id'], 5, 10);

        $body = getJsonBody();
        $content = trim((string)($body['content'] ?? ''));
        $messageType = (string)($body['message_type'] ?? 'text');
        $metadata = $body['metadata'] ?? null;
        $replyToId = isset($body['reply_to_id']) ? (int)$body['reply_to_id'] : null;
        $isEncrypted = !empty($body['is_encrypted']) ? 1 : 0;
        $ttlSeconds = isset($body['ttl_seconds']) ? (int)$body['ttl_seconds'] : ($room['disappear_seconds'] !== null ? (int)$room['disappear_seconds'] : 0);

        if (!in_array($messageType, ['text', 'api_key_grant', 'poll'], true)) {
            jsonError(400, 'INVALID_TYPE', 'Unsupported message_type.');
        }
        if ($messageType === 'poll') {
            $q = is_array($metadata) ? trim((string)($metadata['question'] ?? '')) : '';
            $rawOpts = is_array($metadata) && is_array($metadata['options'] ?? null) ? $metadata['options'] : [];
            $opts = [];
            foreach ($rawOpts as $o) {
                $t = trim((string)$o);
                if ($t !== '') {
                    $opts[] = substr($t, 0, 80);
                }
            }
            if ($q === '' || strlen($q) > 200 || count($opts) < 2 || count($opts) > 5) {
                jsonError(400, 'INVALID_POLL', 'Pertanyaan (1-200 karakter) dan 2-5 opsi wajib diisi.');
            }
            $metadata = ['question' => $q, 'options' => $opts];
            $content = $q;
        } elseif ($content === '' || strlen($content) > 6000) {
            jsonError(400, 'INVALID_CONTENT', 'Message content must be 1-6000 characters.');
        } elseif ($messageType === 'text') {
            $sanitizedMentions = [];
            if (is_array($metadata) && is_array($metadata['mentions'] ?? null)) {
                foreach ($metadata['mentions'] as $entry) {
                    if (!is_array($entry)) {
                        continue;
                    }
                    $mName = trimOrNull($entry['name'] ?? null, 120);
                    if ($mName === null) {
                        continue;
                    }
                    $isEveryone = !empty($entry['is_everyone']) && $user['role'] === 'admin';
                    $sanitizedMentions[] = [
                        'user_id' => isset($entry['user_id']) ? (int)$entry['user_id'] : null,
                        'nim' => trimOrNull($entry['nim'] ?? null, 64) ?? '',
                        'name' => $mName,
                        'is_everyone' => $isEveryone,
                    ];
                    if (count($sanitizedMentions) >= 15) {
                        break;
                    }
                }
            }
            $metadata = !empty($sanitizedMentions) ? ['mentions' => $sanitizedMentions] : null;
        }
        if ($messageType === 'api_key_grant') {
            if ($user['role'] !== 'admin' || $room['type'] !== 'dm') {
                jsonError(403, 'FORBIDDEN', 'Only Admin can send API keys in DM rooms.');
            }
            if (!is_array($metadata) || empty($metadata['provider_id']) || empty($metadata['api_key'])) {
                jsonError(400, 'INVALID_METADATA', 'provider_id and api_key are required.');
            }
        } else {
            $cutoff = gmdate('Y-m-d H:i:s', time() - 5);
            $dupStmt = $pdo->prepare(
                'SELECT id FROM chat_messages WHERE room_id = ? AND sender_id = ? AND content = ? AND created_at >= ? AND is_deleted = 0 LIMIT 1'
            );
            $dupStmt->execute([$roomId, (int)$user['id'], $content, $cutoff]);
            if ($dupStmt->fetch()) {
                jsonError(429, 'DUPLICATE_SPAM', 'Pesan yang sama baru saja dikirim.');
            }
        }

        $replyToContent = null;
        $replyToSenderName = null;
        if ($replyToId !== null && $replyToId > 0) {
            $rq = $pdo->prepare(
                'SELECT m.content, u.name FROM chat_messages m JOIN chat_users u ON u.id = m.sender_id WHERE m.id = ? AND m.room_id = ? AND m.is_deleted = 0 LIMIT 1'
            );
            $rq->execute([$replyToId, $roomId]);
            $rRow = $rq->fetch();
            if ($rRow) {
                $replyToContent = $rRow['content'];
                $replyToSenderName = $rRow['name'];
            } else {
                $replyToId = null;
            }
        } else {
            $replyToId = null;
        }

        $now = gmdate('Y-m-d H:i:s');
        $expiresAt = $ttlSeconds > 0 ? gmdate('Y-m-d H:i:s', time() + $ttlSeconds) : null;
        $metaJson = $metadata !== null ? json_encode($metadata, JSON_UNESCAPED_UNICODE) : null;
        $ins = $pdo->prepare(
            "INSERT INTO chat_messages (room_id, sender_id, reply_to_id, content, message_type, metadata_json, is_encrypted, expires_at, is_deleted, created_at, updated_at)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?, 0, ?, ?)"
        );
        $ins->execute([$roomId, (int)$user['id'], $replyToId, $content, $messageType, $metaJson, $isEncrypted, $expiresAt, $now, $now]);
        $msgId = (int)$pdo->lastInsertId();

        $updRoom = $pdo->prepare('UPDATE chat_rooms SET last_message_at = ?, updated_at = ? WHERE id = ?');
        $updRoom->execute([$now, $now, $roomId]);

        $msgPayload = [
            'id' => $msgId,
            'room_id' => $roomId,
            'sender_id' => (int)$user['id'],
            'sender_nim' => $user['nim'],
            'sender_name' => $user['name'],
            'sender_role' => $user['role'],
            'reply_to_id' => $replyToId,
            'reply_to_content' => $replyToContent,
            'reply_to_sender_name' => $replyToSenderName,
            'content' => $content,
            'message_type' => $messageType,
            'metadata_json' => $metaJson,
            'is_encrypted' => $isEncrypted,
            'edited_at' => null,
            'expires_at' => $expiresAt,
            'read_at' => null,
            'reactions' => (object)[],
            'is_deleted' => 0,
            'created_at' => $now,
        ];
        if ($messageType === 'poll' && is_array($metadata)) {
            $msgPayload['poll_votes'] = [
                'counts' => array_fill(0, count($metadata['options']), 0),
                'my_vote' => null,
            ];
        }
        pusherTrigger($config, "private-room-$roomId", 'room.message', ['message' => $msgPayload]);
        if ($room['type'] === 'dm') {
            pusherTrigger($config, 'private-inbox-admin', 'inbox.updated', ['room_id' => $roomId]);
        }

        jsonResponse(201, ['message' => $msgPayload]);
    }
}

if ($method === 'POST' && preg_match('#^/api/v1/rooms/(\d+)/images$#', $path, $m)) {
    $roomId = (int)$m[1];
    $user = requireAuth($pdo, $config['jwt_secret']);
    ensureNotMuted($user);
    checkRateLimit($pdo, 'msg_img_' . $user['id'], 2, 5);

    $rStmt = $pdo->prepare('SELECT id, type, owner_nim, slow_mode_seconds, announcements_only FROM chat_rooms WHERE id = ? LIMIT 1');
    $rStmt->execute([$roomId]);
    $room = $rStmt->fetch();
    if (!$room) {
        jsonError(404, 'ROOM_NOT_FOUND', 'Chat room not found.');
    }
    if ($room['type'] === 'dm' && $room['owner_nim'] !== $user['nim'] && $user['role'] !== 'admin') {
        jsonError(403, 'FORBIDDEN', 'You do not have access to this room.');
    }
    enforceRoomSendPolicy($pdo, $room, $user);

    if (!isset($_FILES['image']) || !is_array($_FILES['image']) || ($_FILES['image']['error'] ?? UPLOAD_ERR_NO_FILE) !== UPLOAD_ERR_OK) {
        jsonError(400, 'INVALID_IMAGE', 'Image file upload is required.');
    }
    $tmpPath = (string)$_FILES['image']['tmp_name'];
    $size = (int)($_FILES['image']['size'] ?? 0);
    if ($size <= 0 || $size > 5 * 1024 * 1024) {
        jsonError(400, 'IMAGE_TOO_LARGE', 'Image must be between 1 byte and 5 MB.');
    }

    $finfo = new finfo(FILEINFO_MIME_TYPE);
    $mime = (string)$finfo->file($tmpPath);
    if (!in_array($mime, ['image/jpeg', 'image/png', 'image/webp'], true)) {
        jsonError(400, 'UNSUPPORTED_IMAGE_TYPE', 'Only JPEG, PNG, and WebP images are allowed.');
    }

    if (!is_dir($uploadDir)) {
        @mkdir($uploadDir, 0750, true);
    }
    $compressed = compressTo720p($tmpPath, $mime, $uploadDir);
    enforceMediaStorageQuota($uploadDir);

    $caption = trim((string)($_POST['caption'] ?? ''));
    if (strlen($caption) > 1000) {
        $caption = substr($caption, 0, 1000);
    }
    $content = $caption !== '' ? $caption : 'Mengirim gambar';
    $metaJson = json_encode($compressed, JSON_UNESCAPED_UNICODE);
    $now = gmdate('Y-m-d H:i:s');

    $ins = $pdo->prepare(
        "INSERT INTO chat_messages (room_id, sender_id, content, message_type, metadata_json, is_deleted, created_at, updated_at)
         VALUES (?, ?, ?, 'image', ?, 0, ?, ?)"
    );
    $ins->execute([$roomId, (int)$user['id'], $content, $metaJson, $now, $now]);
    $msgId = (int)$pdo->lastInsertId();

    $updRoom = $pdo->prepare('UPDATE chat_rooms SET last_message_at = ?, updated_at = ? WHERE id = ?');
    $updRoom->execute([$now, $now, $roomId]);

    $imgPayload = [
        'id' => $msgId,
        'room_id' => $roomId,
        'sender_id' => (int)$user['id'],
        'sender_nim' => $user['nim'],
        'sender_name' => $user['name'],
        'sender_role' => $user['role'],
        'content' => $content,
        'message_type' => 'image',
        'metadata_json' => $metaJson,
        'reactions' => (object)[],
        'is_deleted' => 0,
        'created_at' => $now,
    ];
    pusherTrigger($config, "private-room-$roomId", 'room.message', ['message' => $imgPayload]);
    if ($room['type'] === 'dm') {
        pusherTrigger($config, 'private-inbox-admin', 'inbox.updated', ['room_id' => $roomId]);
    }

    jsonResponse(201, ['message' => $imgPayload]);
}

if ($method === 'POST' && preg_match('#^/api/v1/rooms/(\d+)/documents$#', $path, $m)) {
    $roomId = (int)$m[1];
    $user = requireAuth($pdo, $config['jwt_secret']);
    ensureNotMuted($user);
    checkRateLimit($pdo, 'msg_doc_' . $user['id'], 3, 10);

    $rStmt = $pdo->prepare('SELECT id, type, owner_nim, slow_mode_seconds, announcements_only FROM chat_rooms WHERE id = ? LIMIT 1');
    $rStmt->execute([$roomId]);
    $room = $rStmt->fetch();
    if (!$room) {
        jsonError(404, 'ROOM_NOT_FOUND', 'Chat room not found.');
    }
    if ($room['type'] === 'dm' && $room['owner_nim'] !== $user['nim'] && $user['role'] !== 'admin') {
        jsonError(403, 'FORBIDDEN', 'You do not have access to this room.');
    }
    enforceRoomSendPolicy($pdo, $room, $user);

    if (!isset($_FILES['document']) || !is_array($_FILES['document']) || ($_FILES['document']['error'] ?? UPLOAD_ERR_NO_FILE) !== UPLOAD_ERR_OK) {
        jsonError(400, 'INVALID_DOCUMENT', 'Document file upload is required.');
    }
    $tmpPath = (string)$_FILES['document']['tmp_name'];
    $size = (int)($_FILES['document']['size'] ?? 0);
    if ($size <= 0 || $size > 10 * 1024 * 1024) {
        jsonError(400, 'DOCUMENT_TOO_LARGE', 'Dokumen maksimal 10 MB.');
    }

    $rawName = basename((string)($_FILES['document']['name'] ?? 'dokumen.pdf'));
    $originalName = preg_replace('/[\x00-\x1F\x7F]/u', '', $rawName) ?: 'dokumen.pdf';
    if (strlen($originalName) > 120) {
        $originalName = substr($originalName, -120);
    }
    $ext = strtolower(pathinfo($originalName, PATHINFO_EXTENSION));
    $allowedExts = ['pdf', 'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx', 'txt', 'zip'];
    if (!in_array($ext, $allowedExts, true)) {
        jsonError(400, 'UNSUPPORTED_DOCUMENT_TYPE', 'Format dokumen tidak didukung.');
    }

    $finfo = new finfo(FILEINFO_MIME_TYPE);
    $mime = (string)$finfo->file($tmpPath);
    $blockedMimes = ['text/x-php', 'application/x-httpd-php', 'text/html', 'application/javascript', 'application/x-executable'];
    if (in_array($mime, $blockedMimes, true)) {
        jsonError(400, 'UNSUPPORTED_DOCUMENT_TYPE', 'Jenis file tidak diizinkan.');
    }

    if (!is_dir($uploadDir)) {
        @mkdir($uploadDir, 0750, true);
    }
    $filename = bin2hex(random_bytes(16)) . '.' . $ext;
    if (!move_uploaded_file($tmpPath, $uploadDir . '/' . $filename)) {
        jsonError(500, 'UPLOAD_FAILED', 'Failed to store uploaded document.');
    }
    enforceMediaStorageQuota($uploadDir);

    $caption = trim((string)($_POST['caption'] ?? ''));
    if (strlen($caption) > 1000) {
        $caption = substr($caption, 0, 1000);
    }
    $content = $caption !== '' ? $caption : $originalName;
    $metaJson = json_encode([
        'filename' => $filename,
        'original_name' => $originalName,
        'mime' => $mime !== '' ? $mime : 'application/octet-stream',
        'size_bytes' => $size,
    ], JSON_UNESCAPED_UNICODE);
    $now = gmdate('Y-m-d H:i:s');

    $ins = $pdo->prepare(
        "INSERT INTO chat_messages (room_id, sender_id, content, message_type, metadata_json, is_deleted, created_at, updated_at)
         VALUES (?, ?, ?, 'document', ?, 0, ?, ?)"
    );
    $ins->execute([$roomId, (int)$user['id'], $content, $metaJson, $now, $now]);
    $msgId = (int)$pdo->lastInsertId();

    $updRoom = $pdo->prepare('UPDATE chat_rooms SET last_message_at = ?, updated_at = ? WHERE id = ?');
    $updRoom->execute([$now, $now, $roomId]);

    $docPayload = [
        'id' => $msgId,
        'room_id' => $roomId,
        'sender_id' => (int)$user['id'],
        'sender_nim' => $user['nim'],
        'sender_name' => $user['name'],
        'sender_role' => $user['role'],
        'content' => $content,
        'message_type' => 'document',
        'metadata_json' => $metaJson,
        'reactions' => (object)[],
        'is_deleted' => 0,
        'created_at' => $now,
    ];
    pusherTrigger($config, "private-room-$roomId", 'room.message', ['message' => $docPayload]);
    if ($room['type'] === 'dm') {
        pusherTrigger($config, 'private-inbox-admin', 'inbox.updated', ['room_id' => $roomId]);
    }

    jsonResponse(201, ['message' => $docPayload]);
}

if ($method === 'GET' && preg_match('#^/api/v1/media/([a-f0-9]{32}\.(?:jpg|png|webp|pdf|doc|docx|xls|xlsx|ppt|pptx|txt|zip))$#', $path, $m)) {
    $filename = $m[1];
    $roomId = (int)($_GET['room_id'] ?? 0);
    if ($roomId <= 0) {
        jsonError(400, 'INVALID_ROOM', 'room_id query parameter is required.');
    }
    $user = requireAuth($pdo, $config['jwt_secret']);

    $rStmt = $pdo->prepare('SELECT id, type, owner_nim FROM chat_rooms WHERE id = ? LIMIT 1');
    $rStmt->execute([$roomId]);
    $room = $rStmt->fetch();
    if (!$room) {
        jsonError(404, 'ROOM_NOT_FOUND', 'Chat room not found.');
    }
    if ($room['type'] === 'dm' && $room['owner_nim'] !== $user['nim'] && $user['role'] !== 'admin') {
        jsonError(403, 'FORBIDDEN', 'You do not have access to this media.');
    }

    $mediaDeletedFilter = $user['role'] === 'admin' ? '' : ' AND is_deleted = 0';
    $mStmt = $pdo->prepare(
        "SELECT metadata_json FROM chat_messages
         WHERE room_id = ? AND message_type IN ('image', 'document')$mediaDeletedFilter AND metadata_json LIKE ?
         LIMIT 1"
    );
    $mStmt->execute([$roomId, '%' . $filename . '%']);
    $mediaRow = $mStmt->fetch();
    if (!$mediaRow) {
        jsonError(404, 'MEDIA_NOT_FOUND', 'Media not found in this room.');
    }

    $filePath = $uploadDir . '/' . $filename;
    if (!is_file($filePath)) {
        jsonError(404, 'MEDIA_MISSING', 'Media file missing on server.');
    }
    $ext = strtolower(pathinfo($filename, PATHINFO_EXTENSION));
    $mime = match ($ext) {
        'png' => 'image/png',
        'webp' => 'image/webp',
        'jpg' => 'image/jpeg',
        'pdf' => 'application/pdf',
        'doc' => 'application/msword',
        'docx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        'xls' => 'application/vnd.ms-excel',
        'xlsx' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        'ppt' => 'application/vnd.ms-powerpoint',
        'pptx' => 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
        'txt' => 'text/plain; charset=utf-8',
        'zip' => 'application/zip',
        default => 'application/octet-stream',
    };
    header('Content-Type: ' . $mime);
    header('X-Content-Type-Options: nosniff');
    if (!in_array($ext, ['jpg', 'png', 'webp'], true)) {
        $meta = is_string($mediaRow['metadata_json'] ?? null) ? json_decode($mediaRow['metadata_json'], true) : null;
        $safeName = preg_replace('/[^a-zA-Z0-9._-]/', '_', (string)($meta['original_name'] ?? $filename)) ?: $filename;
        header('Content-Disposition: inline; filename="' . $safeName . '"');
    }
    header('Cache-Control: private, max-age=86400');
    header('Content-Length: ' . filesize($filePath));
    readfile($filePath);
    exit;
}

if ($method === 'PATCH' && preg_match('#^/api/v1/messages/(\d+)$#', $path, $m)) {
    $msgId = (int)$m[1];
    $user = requireAuth($pdo, $config['jwt_secret']);
    $stmt = $pdo->prepare('SELECT id, room_id, sender_id, message_type, created_at FROM chat_messages WHERE id = ? AND is_deleted = 0 LIMIT 1');
    $stmt->execute([$msgId]);
    $msg = $stmt->fetch();
    if (!$msg) {
        jsonError(404, 'MESSAGE_NOT_FOUND', 'Message not found.');
    }
    if ((int)$msg['sender_id'] !== (int)$user['id']) {
        jsonError(403, 'FORBIDDEN', 'You can only edit your own messages.');
    }
    if ((time() - strtotime($msg['created_at'] . ' UTC')) > 900) {
        jsonError(400, 'EDIT_EXPIRED', 'Pesan hanya dapat diedit dalam 15 menit.');
    }
    $body = getJsonBody();
    $content = trim((string)($body['content'] ?? ''));
    if ($content === '' || strlen($content) > 6000) {
        jsonError(400, 'INVALID_CONTENT', 'Invalid message content.');
    }
    $now = gmdate('Y-m-d H:i:s');
    $upd = $pdo->prepare('UPDATE chat_messages SET content = ?, edited_at = ?, updated_at = ? WHERE id = ?');
    $upd->execute([$content, $now, $now, $msgId]);
    pusherTrigger($config, 'private-room-' . (int)$msg['room_id'], 'room.updated', ['action' => 'edited', 'id' => $msgId]);
    jsonResponse(200, ['id' => $msgId, 'content' => $content, 'edited_at' => $now]);
}

if ($method === 'POST' && preg_match('#^/api/v1/messages/(\d+)/reactions$#', $path, $m)) {
    $msgId = (int)$m[1];
    $user = requireAuth($pdo, $config['jwt_secret']);
    $body = getJsonBody();
    $emoji = trim((string)($body['emoji'] ?? ''));
    if (!in_array($emoji, ['👍', '❤️', '😂', '🔥', '🙏'], true)) {
        jsonError(400, 'INVALID_EMOJI', 'Unsupported reaction emoji.');
    }
    $chk = $pdo->prepare('SELECT id FROM chat_reactions WHERE message_id = ? AND user_id = ? AND emoji = ? LIMIT 1');
    $chk->execute([$msgId, (int)$user['id'], $emoji]);
    if ($chk->fetch()) {
        $del = $pdo->prepare('DELETE FROM chat_reactions WHERE message_id = ? AND user_id = ? AND emoji = ?');
        $del->execute([$msgId, (int)$user['id'], $emoji]);
    } else {
        $ins = $pdo->prepare('INSERT INTO chat_reactions (message_id, user_id, emoji, created_at) VALUES (?, ?, ?, ?)');
        $ins->execute([$msgId, (int)$user['id'], $emoji, gmdate('Y-m-d H:i:s')]);
    }
    $sum = $pdo->prepare('SELECT emoji, COUNT(*) AS cnt FROM chat_reactions WHERE message_id = ? GROUP BY emoji');
    $sum->execute([$msgId]);
    $reactions = [];
    foreach ($sum->fetchAll() as $r) {
        $reactions[$r['emoji']] = (int)$r['cnt'];
    }
    $rRoomStmt = $pdo->prepare('SELECT room_id FROM chat_messages WHERE id = ? LIMIT 1');
    $rRoomStmt->execute([$msgId]);
    $rRoomId = (int)$rRoomStmt->fetchColumn();
    if ($rRoomId > 0) {
        pusherTrigger($config, "private-room-$rRoomId", 'room.updated', ['action' => 'reaction', 'id' => $msgId]);
    }
    jsonResponse(200, ['message_id' => $msgId, 'reactions' => (object)$reactions]);
}

if ($method === 'POST' && preg_match('#^/api/v1/messages/(\d+)/vote$#', $path, $m)) {
    $msgId = (int)$m[1];
    $user = requireAuth($pdo, $config['jwt_secret']);
    $body = getJsonBody();
    $optionIndex = isset($body['option_index']) ? (int)$body['option_index'] : -1;

    $stmt = $pdo->prepare('SELECT id, room_id, message_type, metadata_json, is_deleted FROM chat_messages WHERE id = ? LIMIT 1');
    $stmt->execute([$msgId]);
    $msg = $stmt->fetch();
    if (!$msg || (int)$msg['is_deleted'] === 1 || $msg['message_type'] !== 'poll') {
        jsonError(404, 'POLL_NOT_FOUND', 'Polling tidak ditemukan.');
    }
    $roomId = (int)$msg['room_id'];
    $rStmt = $pdo->prepare('SELECT id, type, owner_nim FROM chat_rooms WHERE id = ? LIMIT 1');
    $rStmt->execute([$roomId]);
    $room = $rStmt->fetch();
    if (!$room || ($room['type'] === 'dm' && $room['owner_nim'] !== $user['nim'] && $user['role'] !== 'admin')) {
        jsonError(403, 'FORBIDDEN', 'You do not have access to this poll.');
    }

    $meta = is_string($msg['metadata_json'] ?? null) ? json_decode($msg['metadata_json'], true) : null;
    $options = is_array($meta['options'] ?? null) ? $meta['options'] : [];
    if ($optionIndex < 0 || $optionIndex >= count($options)) {
        jsonError(400, 'INVALID_OPTION', 'Opsi polling tidak valid.');
    }

    $chk = $pdo->prepare('SELECT id, option_index FROM chat_poll_votes WHERE message_id = ? AND user_id = ? LIMIT 1');
    $chk->execute([$msgId, (int)$user['id']]);
    $existing = $chk->fetch();
    $now = gmdate('Y-m-d H:i:s');
    $myVote = null;
    if ($existing) {
        if ((int)$existing['option_index'] === $optionIndex) {
            $pdo->prepare('DELETE FROM chat_poll_votes WHERE id = ?')->execute([(int)$existing['id']]);
        } else {
            $pdo->prepare('UPDATE chat_poll_votes SET option_index = ?, created_at = ? WHERE id = ?')
                ->execute([$optionIndex, $now, (int)$existing['id']]);
            $myVote = $optionIndex;
        }
    } else {
        $pdo->prepare('INSERT INTO chat_poll_votes (message_id, user_id, option_index, created_at) VALUES (?, ?, ?, ?)')
            ->execute([$msgId, (int)$user['id'], $optionIndex, $now]);
        $myVote = $optionIndex;
    }

    $counts = array_fill(0, count($options), 0);
    $vStmt = $pdo->prepare('SELECT option_index, COUNT(*) AS cnt FROM chat_poll_votes WHERE message_id = ? GROUP BY option_index');
    $vStmt->execute([$msgId]);
    foreach ($vStmt->fetchAll() as $v) {
        $idx = (int)$v['option_index'];
        if ($idx >= 0 && $idx < count($options)) {
            $counts[$idx] = (int)$v['cnt'];
        }
    }

    pusherTrigger($config, "private-room-$roomId", 'room.updated', [
        'action' => 'poll_vote',
        'id' => $msgId,
        'room_id' => $roomId,
        'counts' => $counts,
    ]);
    jsonResponse(200, [
        'message_id' => $msgId,
        'poll_votes' => ['counts' => $counts, 'my_vote' => $myVote],
    ]);
}

if ($method === 'POST' && preg_match('#^/api/v1/rooms/(\d+)/read$#', $path, $m)) {
    $roomId = (int)$m[1];
    $user = requireAuth($pdo, $config['jwt_secret']);
    $now = gmdate('Y-m-d H:i:s');
    $maxStmt = $pdo->prepare('SELECT COALESCE(MAX(id), 0) FROM chat_messages WHERE room_id = ? AND is_deleted = 0');
    $maxStmt->execute([$roomId]);
    $maxId = (int)$maxStmt->fetchColumn();
    $rrUpd = $pdo->prepare(
        'INSERT INTO chat_room_reads (room_id, user_id, last_read_message_id, read_at)
         VALUES (?, ?, ?, ?)
         ON DUPLICATE KEY UPDATE
           last_read_message_id = GREATEST(last_read_message_id, VALUES(last_read_message_id)),
           read_at = VALUES(read_at)'
    );
    $rrUpd->execute([$roomId, (int)$user['id'], $maxId, $now]);
    $upd = $pdo->prepare(
        'UPDATE chat_messages SET read_at = ? WHERE room_id = ? AND sender_id != ? AND read_at IS NULL AND is_deleted = 0'
    );
    $upd->execute([$now, $roomId, (int)$user['id']]);
    pusherTrigger($config, "private-room-$roomId", 'room.updated', [
        'action' => 'read',
        'room_id' => $roomId,
        'reader_id' => (int)$user['id'],
        'last_read_message_id' => $maxId,
        'read_at' => $now,
    ]);
    jsonResponse(200, ['read_at' => $now, 'last_read_message_id' => $maxId]);
}

if ($method === 'GET' && preg_match('#^/api/v1/messages/(\d+)/readers$#', $path, $m)) {
    $msgId = (int)$m[1];
    $user = requireAuth($pdo, $config['jwt_secret']);
    $mStmt = $pdo->prepare('SELECT id, room_id, sender_id, is_deleted FROM chat_messages WHERE id = ? LIMIT 1');
    $mStmt->execute([$msgId]);
    $msg = $mStmt->fetch();
    if (!$msg || (int)$msg['is_deleted'] === 1) {
        jsonError(404, 'MESSAGE_NOT_FOUND', 'Message not found.');
    }
    $roomId = (int)$msg['room_id'];
    $rStmt = $pdo->prepare('SELECT id, type, owner_nim FROM chat_rooms WHERE id = ? LIMIT 1');
    $rStmt->execute([$roomId]);
    $room = $rStmt->fetch();
    if (!$room || ($room['type'] === 'dm' && $room['owner_nim'] !== $user['nim'] && $user['role'] !== 'admin')) {
        jsonError(403, 'FORBIDDEN', 'You do not have access to this message.');
    }
    $rdStmt = $pdo->prepare(
        'SELECT u.id, u.nim, u.name, u.role, rr.read_at
         FROM chat_room_reads rr
         JOIN chat_users u ON u.id = rr.user_id
         WHERE rr.room_id = ? AND rr.last_read_message_id >= ? AND rr.user_id != ?
         ORDER BY rr.read_at DESC
         LIMIT 100'
    );
    $rdStmt->execute([$roomId, $msgId, (int)$msg['sender_id']]);
    $readers = $rdStmt->fetchAll();
    foreach ($readers as &$rd) {
        $rd['id'] = (int)$rd['id'];
    }
    unset($rd);
    jsonResponse(200, [
        'message_id' => $msgId,
        'total_readers' => count($readers),
        'readers' => $readers,
    ]);
}

if ($method === 'POST' && preg_match('#^/api/v1/rooms/(\d+)/typing$#', $path, $m)) {
    $roomId = (int)$m[1];
    $user = requireAuth($pdo, $config['jwt_secret']);
    $upd = $pdo->prepare('REPLACE INTO chat_typing (room_id, user_id, user_name, updated_at) VALUES (?, ?, ?, ?)');
    $upd->execute([$roomId, (int)$user['id'], $user['name'], gmdate('Y-m-d H:i:s')]);
    pusherTrigger($config, "private-room-$roomId", 'room.typing', [
        'room_id' => $roomId,
        'user_id' => (int)$user['id'],
        'user_name' => $user['name'],
    ]);
    jsonResponse(200, ['ok' => true]);
}

if ($method === 'POST' && preg_match('#^/api/v1/rooms/(\d+)/pin$#', $path, $m)) {
    $roomId = (int)$m[1];
    $user = requireAuth($pdo, $config['jwt_secret']);
    if ($user['role'] !== 'admin') {
        jsonError(403, 'FORBIDDEN', 'Admin only.');
    }
    $body = getJsonBody();
    $msgId = isset($body['message_id']) ? (int)$body['message_id'] : null;
    $upd = $pdo->prepare('UPDATE chat_rooms SET pinned_message_id = ?, updated_at = ? WHERE id = ?');
    $upd->execute([$msgId && $msgId > 0 ? $msgId : null, gmdate('Y-m-d H:i:s'), $roomId]);
    jsonResponse(200, ['room_id' => $roomId, 'pinned_message_id' => $msgId]);
}

if ($method === 'POST' && preg_match('#^/api/v1/rooms/(\d+)/disappear$#', $path, $m)) {
    $roomId = (int)$m[1];
    $user = requireAuth($pdo, $config['jwt_secret']);
    $rStmt = $pdo->prepare('SELECT id, type, owner_nim FROM chat_rooms WHERE id = ? LIMIT 1');
    $rStmt->execute([$roomId]);
    $room = $rStmt->fetch();
    if (!$room || ($room['type'] === 'dm' && $room['owner_nim'] !== $user['nim'] && $user['role'] !== 'admin') || ($room['type'] === 'group' && $user['role'] !== 'admin')) {
        jsonError(403, 'FORBIDDEN', 'Not allowed.');
    }
    $body = getJsonBody();
    $sec = isset($body['disappear_seconds']) ? (int)$body['disappear_seconds'] : 0;
    $val = $sec > 0 ? $sec : null;
    $upd = $pdo->prepare('UPDATE chat_rooms SET disappear_seconds = ?, updated_at = ? WHERE id = ?');
    $upd->execute([$val, gmdate('Y-m-d H:i:s'), $roomId]);
    jsonResponse(200, ['room_id' => $roomId, 'disappear_seconds' => $val]);
}

if ($method === 'POST' && preg_match('#^/api/v1/messages/(\d+)/consume-key$#', $path, $m)) {
    $msgId = (int)$m[1];
    $user = requireAuth($pdo, $config['jwt_secret']);
    $sel = $pdo->prepare(
        "SELECT room_id FROM chat_messages WHERE id = ? AND message_type = 'api_key_grant' AND is_deleted = 0 LIMIT 1"
    );
    $sel->execute([$msgId]);
    $row = $sel->fetch();
    $now = gmdate('Y-m-d H:i:s');
    $del = $pdo->prepare(
        "UPDATE chat_messages SET is_deleted = 1, updated_at = ? WHERE id = ? AND message_type = 'api_key_grant' AND is_deleted = 0"
    );
    $del->execute([$now, $msgId]);
    if ($row) {
        $roomId = (int)$row['room_id'];
        pusherTrigger($config, "private-room-$roomId", 'room.deleted', [
            'id' => $msgId,
            'room_id' => $roomId,
            'hard_deleted' => false,
        ]);
    }
    jsonResponse(200, ['consumed' => true, 'id' => $msgId]);
}

if ($method === 'DELETE' && preg_match('#^/api/v1/messages/(\d+)$#', $path, $m)) {
    $msgId = (int)$m[1];
    $user = requireAuth($pdo, $config['jwt_secret']);

    $stmt = $pdo->prepare('SELECT id, room_id, sender_id, message_type, metadata_json, is_deleted FROM chat_messages WHERE id = ? LIMIT 1');
    $stmt->execute([$msgId]);
    $msg = $stmt->fetch();
    if (!$msg) {
        jsonError(404, 'MESSAGE_NOT_FOUND', 'Message not found.');
    }
    if ((int)$msg['sender_id'] !== (int)$user['id'] && $user['role'] !== 'admin') {
        jsonError(403, 'FORBIDDEN', 'You cannot delete this message.');
    }
    if ($user['role'] !== 'admin' && (int)$msg['is_deleted'] === 1) {
        jsonResponse(200, ['deleted' => true, 'id' => $msgId, 'already_deleted' => true]);
    }

    if ($user['role'] === 'admin') {
        if (in_array($msg['message_type'], ['image', 'document'], true)) {
            unlinkMediaFromMetadata($msg['metadata_json'], $uploadDir);
        }
        $pdo->prepare('UPDATE chat_rooms SET pinned_message_id = NULL WHERE id = ? AND pinned_message_id = ?')
            ->execute([(int)$msg['room_id'], $msgId]);
        $pdo->prepare('DELETE FROM chat_reactions WHERE message_id = ?')->execute([$msgId]);
        $pdo->prepare('DELETE FROM chat_poll_votes WHERE message_id = ?')->execute([$msgId]);
        $pdo->prepare('DELETE FROM chat_messages WHERE id = ?')->execute([$msgId]);
        pusherTrigger($config, 'private-room-' . (int)$msg['room_id'], 'room.deleted', [
            'id' => $msgId,
            'room_id' => (int)$msg['room_id'],
            'hard_deleted' => true,
        ]);
        jsonResponse(200, ['deleted' => true, 'hard_deleted' => true, 'id' => $msgId]);
    }

    $now = gmdate('Y-m-d H:i:s');
    $del = $pdo->prepare('UPDATE chat_messages SET is_deleted = 1, updated_at = ? WHERE id = ?');
    $del->execute([$now, $msgId]);
    pusherTrigger($config, 'private-room-' . (int)$msg['room_id'], 'room.deleted', [
        'id' => $msgId,
        'room_id' => (int)$msg['room_id'],
        'hard_deleted' => false,
    ]);
    jsonResponse(200, ['deleted' => true, 'id' => $msgId]);
}

if ($method === 'POST' && $path === '/api/v1/presence/heartbeat') {
    $user = requireAuth($pdo, $config['jwt_secret']);
    $body = getJsonBody();
    $activity = trim((string)($body['activity'] ?? ''));
    $course = trim((string)($body['course'] ?? ''));
    $section = trim((string)($body['section'] ?? ''));
    $rawStatus = strtolower(trim((string)($body['status'] ?? 'online')));
    $presenceState = in_array($rawStatus, ['online', 'away', 'offline'], true) ? $rawStatus : 'online';

    $activityVal = $activity !== '' ? substr($activity, 0, 120) : null;
    $courseVal = $course !== '' ? substr($course, 0, 160) : null;
    $sectionVal = $section !== '' ? substr($section, 0, 120) : null;
    $now = gmdate('Y-m-d H:i:s');

    $lastIp = trimOrNull(getClientIp(), 64);

    $upd = $pdo->prepare(
        'UPDATE chat_users SET last_seen_at = ?, presence_state = ?, current_activity = ?, current_course = ?, current_section = ?, last_ip = COALESCE(?, last_ip), updated_at = ? WHERE id = ?'
    );
    $upd->execute([$now, $presenceState, $activityVal, $courseVal, $sectionVal, $lastIp, $now, (int)$user['id']]);
    jsonResponse(200, ['ok' => true, 'presence_state' => $presenceState]);
}

if ($method === 'GET' && $path === '/api/v1/admin/dashboard') {
    $user = requireAuth($pdo, $config['jwt_secret']);
    if ($user['role'] !== 'admin') {
        jsonError(403, 'FORBIDDEN', 'Admin only.');
    }

    $stmt = $pdo->query(
        'SELECT id, nim, name, role, last_seen_at, presence_state, current_activity, current_course, current_section, muted_until, is_blocked, block_reason
         FROM chat_users
         ORDER BY last_seen_at DESC, id DESC
         LIMIT 200'
    );
    $rows = $stmt->fetchAll();

    $onlineCutoff = gmdate('Y-m-d H:i:s', time() - 90);
    $todayPrefix = gmdate('Y-m-d');
    $onlineCount = 0;
    $activeMentariCount = 0;
    $activeTodayCount = 0;

    foreach ($rows as &$r) {
        $r['id'] = (int)$r['id'];
        $r['is_blocked'] = (int)($r['is_blocked'] ?? 0) === 1;
        $lastSeen = $r['last_seen_at'] ?? null;
        $state = (string)($r['presence_state'] ?? 'online');
        $r['presence_state'] = $state;
        $isOnline = $lastSeen !== null && $lastSeen >= $onlineCutoff && $state === 'online';
        $r['is_online'] = $isOnline;
        if ($isOnline) {
            $onlineCount++;
            if (!empty($r['current_section'])) {
                $activeMentariCount++;
            }
        }
        if ($lastSeen !== null && str_starts_with($lastSeen, $todayPrefix)) {
            $activeTodayCount++;
        }
    }
    unset($r);

    jsonResponse(200, [
        'summary' => [
            'online_count' => $onlineCount,
            'active_mentari_count' => $activeMentariCount,
            'active_today_count' => $activeTodayCount,
            'total_users' => count($rows),
        ],
        'users' => $rows,
    ]);
}

if ($method === 'GET' && preg_match('#^/api/v1/admin/users/(\d+)/detail$#', $path, $m)) {
    $targetUserId = (int)$m[1];
    $user = requireAuth($pdo, $config['jwt_secret']);
    if ($user['role'] !== 'admin') {
        jsonError(403, 'FORBIDDEN', 'Admin only.');
    }

    $stmt = $pdo->prepare(
        'SELECT id, nim, name, role, prodi, fakultas, semester, kelas, shift, student_status, email_masked, phone_masked,
                device_model, app_version, last_ip, biodata_verified, last_seen_at, presence_state,
                current_activity, current_course, current_section, muted_until, is_blocked, block_reason, created_at
         FROM chat_users
         WHERE id = ?
         LIMIT 1'
    );
    $stmt->execute([$targetUserId]);
    $row = $stmt->fetch();
    if (!$row) {
        jsonError(404, 'USER_NOT_FOUND', 'User not found.');
    }

    $msgStmt = $pdo->prepare(
        'SELECT COUNT(*) AS total_messages, SUM(CASE WHEN is_deleted = 1 THEN 1 ELSE 0 END) AS deleted_messages
         FROM chat_messages
         WHERE sender_id = ?'
    );
    $msgStmt->execute([$targetUserId]);
    $msgStats = $msgStmt->fetch() ?: [];

    $lastIp = trim((string)($row['last_ip'] ?? ''));
    $sharedIpNimCount = 0;
    $sharedIpAccounts = [];
    if ($lastIp !== '') {
        $ipCutoff = gmdate('Y-m-d H:i:s', time() - 86400);
        $cntStmt = $pdo->prepare(
            'SELECT COUNT(DISTINCT id) AS cnt FROM chat_users WHERE last_ip = ? AND last_seen_at >= ?'
        );
        $cntStmt->execute([$lastIp, $ipCutoff]);
        $sharedIpNimCount = (int)($cntStmt->fetch()['cnt'] ?? 0);

        $accStmt = $pdo->prepare(
            'SELECT nim, name FROM chat_users WHERE last_ip = ? AND id != ? AND last_seen_at >= ? ORDER BY last_seen_at DESC LIMIT 5'
        );
        $accStmt->execute([$lastIp, $targetUserId, $ipCutoff]);
        $sharedIpAccounts = $accStmt->fetchAll() ?: [];
    }

    $riskFlags = [];
    if ($sharedIpNimCount >= 3) {
        $riskFlags[] = 'MULTI_ACCOUNT_IP';
    }
    $biodataVerified = (int)($row['biodata_verified'] ?? 0) === 1;
    if (!$biodataVerified) {
        $riskFlags[] = 'UNVERIFIED_BIODATA';
    }
    $studentStatus = trim((string)($row['student_status'] ?? ''));
    if ($studentStatus !== '' && stripos($studentStatus, 'aktif') === false) {
        $riskFlags[] = 'NON_ACTIVE_STUDENT';
    }
    $isBlocked = (int)($row['is_blocked'] ?? 0) === 1;
    if ($isBlocked) {
        $riskFlags[] = 'BLOCKED_ACCOUNT';
    }

    $onlineCutoff = gmdate('Y-m-d H:i:s', time() - 90);
    $lastSeen = $row['last_seen_at'] ?? null;
    $state = (string)($row['presence_state'] ?? 'online');
    $isOnline = $lastSeen !== null && $lastSeen >= $onlineCutoff && $state === 'online';

    logAdminAudit($pdo, (int)$user['id'], $targetUserId, 'VIEW_USER_DETAIL', null);

    jsonResponse(200, [
        'user' => [
            'id' => (int)$row['id'],
            'nim' => $row['nim'],
            'name' => $row['name'],
            'role' => $row['role'],
            'prodi' => $row['prodi'],
            'fakultas' => $row['fakultas'],
            'semester' => $row['semester'],
            'kelas' => $row['kelas'],
            'shift' => $row['shift'],
            'student_status' => $row['student_status'],
            'email_masked' => $row['email_masked'],
            'phone_masked' => $row['phone_masked'],
            'device_model' => $row['device_model'],
            'app_version' => $row['app_version'],
            'last_ip' => $row['last_ip'],
            'biodata_verified' => $biodataVerified,
            'is_online' => $isOnline,
            'presence_state' => $state,
            'last_seen_at' => $lastSeen,
            'current_activity' => $row['current_activity'],
            'current_course' => $row['current_course'],
            'current_section' => $row['current_section'],
            'muted_until' => $row['muted_until'],
            'is_blocked' => $isBlocked,
            'block_reason' => $row['block_reason'],
            'total_messages' => (int)($msgStats['total_messages'] ?? 0),
            'deleted_messages' => (int)($msgStats['deleted_messages'] ?? 0),
            'shared_ip_nim_count' => $sharedIpNimCount,
            'shared_ip_accounts' => $sharedIpAccounts,
            'risk_flags' => $riskFlags,
            'created_at' => $row['created_at'],
        ],
    ]);
}

if ($method === 'POST' && preg_match('#^/api/v1/admin/users/(\d+)/block$#', $path, $m)) {
    $targetUserId = (int)$m[1];
    $user = requireAuth($pdo, $config['jwt_secret']);
    if ($user['role'] !== 'admin') {
        jsonError(403, 'FORBIDDEN', 'Admin only.');
    }

    $tStmt = $pdo->prepare('SELECT id, role FROM chat_users WHERE id = ? LIMIT 1');
    $tStmt->execute([$targetUserId]);
    $target = $tStmt->fetch();
    if (!$target) {
        jsonError(404, 'USER_NOT_FOUND', 'User not found.');
    }
    if ($target['role'] === 'admin') {
        jsonError(400, 'CANNOT_BLOCK_ADMIN', 'Tidak dapat memblokir akun Admin.');
    }

    $body = getJsonBody();
    $blocked = !empty($body['blocked']);
    $reason = trim((string)($body['reason'] ?? ''));
    $reasonVal = ($blocked && $reason !== '') ? substr($reason, 0, 255) : null;
    $now = gmdate('Y-m-d H:i:s');

    $upd = $pdo->prepare('UPDATE chat_users SET is_blocked = ?, block_reason = ?, updated_at = ? WHERE id = ?');
    $upd->execute([$blocked ? 1 : 0, $reasonVal, $now, $targetUserId]);

    if ($blocked) {
        $rev = $pdo->prepare('UPDATE chat_refresh_tokens SET revoked_at = ?, updated_at = ? WHERE user_id = ? AND revoked_at IS NULL');
        $rev->execute([$now, $now, $targetUserId]);
    }

    logAdminAudit($pdo, (int)$user['id'], $targetUserId, $blocked ? 'BLOCK_USER' : 'UNBLOCK_USER', $reasonVal);

    jsonResponse(200, [
        'user_id' => $targetUserId,
        'is_blocked' => $blocked,
        'block_reason' => $reasonVal,
    ]);
}

if ($method === 'POST' && preg_match('#^/api/v1/admin/users/(\d+)/mute$#', $path, $m)) {
    $targetUserId = (int)$m[1];
    $user = requireAuth($pdo, $config['jwt_secret']);
    if ($user['role'] !== 'admin') {
        jsonError(403, 'FORBIDDEN', 'Admin only.');
    }

    $body = getJsonBody();
    $minutes = (int)($body['duration_minutes'] ?? 0);
    $mutedUntil = null;
    if ($minutes < 0) {
        $mutedUntil = gmdate('Y-m-d H:i:s', time() + 86400 * 3650);
    } elseif ($minutes > 0) {
        $mutedUntil = gmdate('Y-m-d H:i:s', time() + $minutes * 60);
    }

    $now = gmdate('Y-m-d H:i:s');
    $upd = $pdo->prepare('UPDATE chat_users SET muted_until = ?, updated_at = ? WHERE id = ?');
    $upd->execute([$mutedUntil, $now, $targetUserId]);
    logAdminAudit($pdo, (int)$user['id'], $targetUserId, $mutedUntil === null ? 'UNMUTE_USER' : 'MUTE_USER', $mutedUntil);
    jsonResponse(200, ['user_id' => $targetUserId, 'muted_until' => $mutedUntil]);
}

if ($method === 'DELETE' && preg_match('#^/api/v1/admin/rooms/(\d+)/users/(\d+)/messages$#', $path, $m)) {
    $roomId = (int)$m[1];
    $targetUserId = (int)$m[2];
    $user = requireAuth($pdo, $config['jwt_secret']);
    if ($user['role'] !== 'admin') {
        jsonError(403, 'FORBIDDEN', 'Admin only.');
    }

    $imgStmt = $pdo->prepare(
        "SELECT metadata_json FROM chat_messages WHERE room_id = ? AND sender_id = ? AND message_type IN ('image', 'document')"
    );
    $imgStmt->execute([$roomId, $targetUserId]);
    foreach ($imgStmt->fetchAll() as $row) {
        unlinkMediaFromMetadata($row['metadata_json'], $uploadDir);
    }

    $pdo->prepare(
        'DELETE r FROM chat_reactions r INNER JOIN chat_messages m ON m.id = r.message_id WHERE m.room_id = ? AND m.sender_id = ?'
    )->execute([$roomId, $targetUserId]);
    $del = $pdo->prepare('DELETE FROM chat_messages WHERE room_id = ? AND sender_id = ?');
    $del->execute([$roomId, $targetUserId]);
    pusherTrigger($config, "private-room-$roomId", 'room.updated', ['action' => 'purged', 'room_id' => $roomId]);
    jsonResponse(200, ['purged' => $del->rowCount()]);
}

jsonError(404, 'NOT_FOUND', 'Endpoint not found.');
