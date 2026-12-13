<?php
declare(strict_types=1);

return [
    'db_host' => '127.0.0.1',
    'db_name' => 'dimasal2_chat',
    'db_user' => 'dimasal2_chatuser',
    'db_pass' => 'REPLACE_WITH_STRONG_DB_PASSWORD',
    'jwt_secret' => 'REPLACE_WITH_64_HEX_JWT_SECRET',
    // Format: pbkdf2_sha256:600000:<salt_hex>:<hash_hex> or password_hash() bcrypt/argon2id
    'admin_passphrase_hash' => 'REPLACE_WITH_HASHED_ADMIN_PASSPHRASE',
];
