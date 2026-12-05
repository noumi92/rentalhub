<?php
header('Content-Type: application/json');
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: GET, POST, DELETE, OPTIONS');
header('Access-Control-Allow-Headers: Authorization, Content-Type, Origin, Accept');

if (($_SERVER['REQUEST_METHOD'] ?? '') === 'OPTIONS') {
    http_response_code(204);
    exit;
}

// Shared secret key matched with Flutter App (CPanelStorageClient)
$SECRET_KEY = getenv('CPANEL_HMAC_SECRET') ?: 'RENTALHUB_HMAC_SECURE_STORAGE_SECRET_2026';

// 1. Authorization Header Validation (handles Apache/CGI/FastCGI header forwarding)
$authHeader = $_SERVER['HTTP_AUTHORIZATION']
    ?? $_SERVER['REDIRECT_HTTP_AUTHORIZATION']
    ?? '';
if ($authHeader === '' && function_exists('apache_request_headers')) {
    $headers = apache_request_headers();
    $authHeader = $headers['Authorization'] ?? $headers['authorization'] ?? '';
}

if (!preg_match('/^Bearer\s+(.+)$/i', $authHeader, $matches)) {
    http_response_code(401);
    echo json_encode(['error' => 'Missing or malformed Authorization header']);
    exit;
}

$token = $matches[1];
$decoded = base64_decode($token, true);
$tokenParts = $decoded !== false ? explode(':', $decoded) : [];
if (count($tokenParts) !== 2) {
    http_response_code(401);
    echo json_encode(['error' => 'Invalid token structure']);
    exit;
}

list($timestamp, $receivedHash) = $tokenParts;

// 2. Replay Attack Window Check (300 seconds)
if (!ctype_digit($timestamp) || abs(time() - intval($timestamp)) > 300) {
    http_response_code(403);
    echo json_encode(['error' => 'Token expired']);
    exit;
}

// 3. HMAC-SHA256 Signature Verification
$expectedHash = hash_hmac('sha256', $timestamp, $SECRET_KEY);
if (!hash_equals($expectedHash, $receivedHash)) {
    http_response_code(403);
    echo json_encode(['error' => 'Invalid HMAC signature']);
    exit;
}

$resourcesDir = __DIR__ . '/resources/';
$chunksRoot = $resourcesDir . '.chunks/';
if (!is_dir($chunksRoot)) {
    mkdir($chunksRoot, 0755, true);
}

$method = $_SERVER['REQUEST_METHOD'] ?? 'GET';

function sanitizeUploadId(string $id): string {
    return preg_replace('/[^a-zA-Z0-9_-]/', '', $id);
}

function removeDirRecursive(string $dir): void {
    if (!is_dir($dir)) return;
    $items = scandir($dir);
    if ($items === false) return;
    foreach ($items as $item) {
        if ($item === '.' || $item === '..') continue;
        $path = $dir . DIRECTORY_SEPARATOR . $item;
        if (is_dir($path)) {
            removeDirRecursive($path);
        } else {
            @unlink($path);
        }
    }
    @rmdir($dir);
}

// GET ?uploadId=... -> returns list of already uploaded chunk indices so client can resume
if ($method === 'GET') {
    $uploadId = sanitizeUploadId((string)($_GET['uploadId'] ?? ''));
    if ($uploadId === '') {
        http_response_code(400);
        echo json_encode(['error' => 'Missing uploadId']);
        exit;
    }
    $chunkDir = $chunksRoot . $uploadId;
    $uploaded = [];
    if (is_dir($chunkDir)) {
        foreach (scandir($chunkDir) ?: [] as $f) {
            if (preg_match('/^(\d+)\.part$/', $f, $m)) {
                $uploaded[] = intval($m[1]);
            }
        }
        sort($uploaded);
    }
    echo json_encode([
        'uploadId' => $uploadId,
        'uploadedChunks' => $uploaded,
    ]);
    exit;
}

// DELETE ?uploadId=... -> cancels an in-progress upload and cleans up partial chunks
if ($method === 'DELETE') {
    $uploadId = sanitizeUploadId((string)($_GET['uploadId'] ?? ''));
    if ($uploadId !== '') {
        removeDirRecursive($chunksRoot . $uploadId);
    }
    echo json_encode(['success' => true]);
    exit;
}

// POST -> upload one chunk, cancel, or finalize
if ($method !== 'POST') {
    http_response_code(405);
    echo json_encode(['error' => 'Method not allowed']);
    exit;
}

$action = $_POST['action'] ?? 'chunk';
$uploadId = sanitizeUploadId((string)($_POST['uploadId'] ?? ''));
if ($uploadId === '' || strlen($uploadId) > 80) {
    http_response_code(400);
    echo json_encode(['error' => 'Invalid uploadId']);
    exit;
}

$chunkDir = $chunksRoot . $uploadId;

if ($action === 'cancel') {
    removeDirRecursive($chunkDir);
    echo json_encode(['success' => true]);
    exit;
}

$totalChunks = intval($_POST['totalChunks'] ?? 0);
$chunkIndex = intval($_POST['chunkIndex'] ?? -1);
$originalName = basename((string)($_POST['fileName'] ?? 'file.bin'));

// Allowed extensions for admin drivers, softwares, archives, and PDFs
$allowedExtensions = [
    'pdf', 'zip', 'rar', '7z', 'tar', 'gz',
    'exe', 'msi', 'apk', 'dmg', 'pkg', 'deb', 'rpm',
    'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx', 'txt', 'csv',
    'inf', 'dll', 'sys', 'bin', 'iso', 'img', 'jar',
    'png', 'jpg', 'jpeg', 'webp',
];

$ext = strtolower(pathinfo($originalName, PATHINFO_EXTENSION));
if ($ext === '' || !in_array($ext, $allowedExtensions, true)) {
    http_response_code(415);
    echo json_encode(['error' => 'Unsupported file extension: .' . $ext]);
    exit;
}

if ($totalChunks < 1 || $totalChunks > 600 || $chunkIndex < 0 || $chunkIndex >= $totalChunks) {
    http_response_code(400);
    echo json_encode(['error' => 'Invalid chunkIndex or totalChunks']);
    exit;
}

if (!isset($_FILES['chunk']) || $_FILES['chunk']['error'] !== UPLOAD_ERR_OK) {
    http_response_code(400);
    echo json_encode(['error' => 'Chunk file missing or upload error']);
    exit;
}

if (!is_dir($chunkDir)) {
    mkdir($chunkDir, 0755, true);
}

$chunkPath = $chunkDir . '/' . $chunkIndex . '.part';
if (!move_uploaded_file($_FILES['chunk']['tmp_name'], $chunkPath)) {
    http_response_code(500);
    echo json_encode(['error' => 'Failed to save chunk ' . $chunkIndex]);
    exit;
}

// Check if all chunks have arrived
$allPresent = true;
for ($i = 0; $i < $totalChunks; $i++) {
    if (!is_file($chunkDir . '/' . $i . '.part')) {
        $allPresent = false;
        break;
    }
}

if (!$allPresent) {
    echo json_encode([
        'success' => true,
        'completed' => false,
        'chunkIndex' => $chunkIndex,
    ]);
    exit;
}

// Assemble final file
$safeStem = preg_replace('/[^a-zA-Z0-9._-]/', '_', pathinfo($originalName, PATHINFO_FILENAME));
$safeStem = trim(substr($safeStem, 0, 60), '._-');
if ($safeStem === '') {
    $safeStem = 'resource';
}
$finalName = $safeStem . '_' . bin2hex(random_bytes(8)) . '.' . $ext;
$finalPath = $resourcesDir . $finalName;

$out = fopen($finalPath, 'wb');
if ($out === false) {
    http_response_code(500);
    echo json_encode(['error' => 'Failed to create final resource file']);
    exit;
}

$totalSize = 0;
for ($i = 0; $i < $totalChunks; $i++) {
    $partPath = $chunkDir . '/' . $i . '.part';
    $in = fopen($partPath, 'rb');
    if ($in === false) {
        fclose($out);
        @unlink($finalPath);
        http_response_code(500);
        echo json_encode(['error' => 'Failed to read chunk ' . $i]);
        exit;
    }
    $copied = stream_copy_to_stream($in, $out);
    fclose($in);
    if ($copied === false) {
        fclose($out);
        @unlink($finalPath);
        http_response_code(500);
        echo json_encode(['error' => 'Failed to assemble chunk ' . $i]);
        exit;
    }
    $totalSize += $copied;
}
fclose($out);
removeDirRecursive($chunkDir);

$protocol = (!empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off') ? 'https://' : 'http://';
$publicUrl = $protocol . $_SERVER['HTTP_HOST'] . '/storage/resources/' . $finalName;

http_response_code(200);
echo json_encode([
    'success' => true,
    'completed' => true,
    'key' => 'resources/' . $finalName,
    'filename' => $finalName,
    'url' => $publicUrl,
    'size' => $totalSize,
]);
