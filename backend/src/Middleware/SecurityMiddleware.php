<?php
declare(strict_types=1);

namespace VS\Middleware;

use VS\Config\Config;
use VS\Http\ApiException;
use VS\Http\Request;

final class SecurityMiddleware
{
    public static function handle(Request $request): void
    {
        header_remove('X-Powered-By');
        header('X-Content-Type-Options: nosniff');
        header('X-Frame-Options: DENY');
        header('Referrer-Policy: no-referrer');
        header('Cache-Control: no-store');

        if ($request->isHttps()) {
            header('Strict-Transport-Security: max-age=31536000');
        } elseif (Config::bool('REQUIRE_HTTPS', Config::get('APP_ENV', 'production') === 'production')) {
            throw new ApiException(403, 'HTTPS_REQUIRED', 'Use HTTPS.');
        }
    }
}
