<?php
declare(strict_types=1);

namespace VS;

use Throwable;
use VS\Config\Config;
use VS\Controllers\AuthController;
use VS\Controllers\EventController;
use VS\Controllers\FoodCatalogController;
use VS\Controllers\HistoryController;
use VS\Controllers\PdfController;
use VS\Controllers\UserController;
use VS\Database\Connection;
use VS\Http\ApiException;
use VS\Http\Request;
use VS\Http\Response;
use VS\Middleware\AuthMiddleware;
use VS\Middleware\SecurityMiddleware;
use VS\Repositories\EventRepository;
use VS\Repositories\UserRepository;
use VS\Services\ActivityLogger;
use VS\Services\AuthService;
use VS\Services\CatalogService;
use VS\Services\EventService;
use VS\Services\HistoryService;
use VS\Services\PdfService;
use VS\Services\UserService;

final class App
{
    private const PUBLIC_ROUTE = 0;
    private const USER = 1;
    private const ADMIN = 2;
    private const PENDING_OK = 3; // signed in, allowed while a password change is pending

  public static function run(): void
{
    $origin = $_SERVER['HTTP_ORIGIN'] ?? '';

    if (preg_match('#^http://(localhost|127\.0\.0\.1):\d+$#D', $origin)) {
        header("Access-Control-Allow-Origin: $origin");
        header('Vary: Origin');
        header('Access-Control-Allow-Headers: Content-Type, Authorization');
        header('Access-Control-Allow-Methods: GET, POST, PUT, PATCH, DELETE, OPTIONS');
    }

    if (($_SERVER['REQUEST_METHOD'] ?? '') === 'OPTIONS') {
        http_response_code(204);
        exit;
    }

    $request = new Request();

    try {
        SecurityMiddleware::handle($request);
        self::dispatch($request);
    } catch (ApiException $e) {
        Response::error($e);
    } catch (Throwable $e) {
        error_log('[vs-api] ' . $e);
        $message = Config::bool('APP_DEBUG') ? $e->getMessage() : 'Something went wrong on the server.';
        Response::error(new ApiException(500, 'SERVER_ERROR', $message));
    }
}

    private static function dispatch(Request $request): void
    {
        $event = '(?<id>\d{1,18}|[0-9a-fA-F-]{36})';
        $num = '(?<id>\d{1,18})';
        $ver = '(?<version>current|\d{1,9})';

        // [method, pattern, access, controller, action]
        $routes = [
            ['POST', '/api/auth/login', self::PUBLIC_ROUTE, 'auth', 'login'],
            ['POST', '/api/auth/forgot-password', self::PUBLIC_ROUTE, 'auth', 'forgotPassword'],
            ['POST', '/api/auth/logout', self::PENDING_OK, 'auth', 'logout'],
            ['GET', '/api/auth/me', self::PENDING_OK, 'auth', 'me'],
            ['POST', '/api/auth/change-password', self::PENDING_OK, 'auth', 'changePassword'],

            ['POST', '/api/events', self::USER, 'event', 'create'],
            ['GET', '/api/events', self::USER, 'event', 'index'],
            ['GET', "/api/events/{$event}", self::USER, 'event', 'show'],
            ['PUT', "/api/events/{$event}", self::USER, 'event', 'update'],
            ['DELETE', "/api/events/{$event}", self::ADMIN, 'event', 'delete'],

            ['GET', '/api/history/daily', self::USER, 'history', 'daily'],
            ['GET', '/api/history/weekly', self::USER, 'history', 'weekly'],
            ['GET', '/api/history/monthly', self::USER, 'history', 'monthly'],

            ['POST', "/api/events/{$event}/pdfs", self::USER, 'pdf', 'upload'],
            ['GET', "/api/events/{$event}/pdfs", self::USER, 'pdf', 'index'],
            ['GET', "/api/events/{$event}/pdfs/{$ver}", self::USER, 'pdf', 'view'],
            ['GET', "/api/events/{$event}/pdfs/{$ver}/download", self::USER, 'pdf', 'download'],
            ['GET', "/api/events/{$event}/pdfs/{$ver}/verify", self::USER, 'pdf', 'verify'],

            ['GET', '/api/food-catalog', self::USER, 'catalog', 'index'],
            ['POST', '/api/food-catalog', self::ADMIN, 'catalog', 'create'],
            ['PUT', "/api/food-catalog/{$num}", self::ADMIN, 'catalog', 'update'],
            ['PATCH', "/api/food-catalog/{$num}/status", self::ADMIN, 'catalog', 'status'],

            ['GET', '/api/users', self::ADMIN, 'user', 'index'],
            ['POST', '/api/users', self::ADMIN, 'user', 'create'],
            ['GET', "/api/users/{$num}", self::ADMIN, 'user', 'show'],
            ['PUT', "/api/users/{$num}", self::ADMIN, 'user', 'update'],
            ['PATCH', "/api/users/{$num}/status", self::ADMIN, 'user', 'status'],
            ['PATCH', "/api/users/{$num}/role", self::ADMIN, 'user', 'role'],
            ['POST', "/api/users/{$num}/reset-password", self::ADMIN, 'user', 'resetPassword'],
            ['GET', '/api/password-reset-requests', self::ADMIN, 'user', 'resetRequests'],
            ['POST', "/api/password-reset-requests/{$num}/complete", self::ADMIN, 'user', 'completeReset'],
            ['POST', "/api/password-reset-requests/{$num}/reject", self::ADMIN, 'user', 'rejectReset'],
            ['GET', '/api/activity-logs', self::ADMIN, 'user', 'activity'],
        ];

        $path = $request->path();
        $allowed = [];
        foreach ($routes as [$method, $pattern, $access, $controller, $action]) {
            if (!preg_match("#^{$pattern}$#D", $path, $match)) {
                continue;
            }
            if ($method !== $request->method()) {
                $allowed[] = $method;
                continue;
            }
            $request->params = array_filter($match, 'is_string', ARRAY_FILTER_USE_KEY);
            $db = new Connection();
            if ($access !== self::PUBLIC_ROUTE) {
                (new AuthMiddleware($db))->handle($request, $access === self::ADMIN, $access === self::PENDING_OK);
            }
            self::controller($controller, $db)->{$action}($request);
            return;
        }
        if ($allowed !== []) {
            throw new ApiException(405, 'METHOD_NOT_ALLOWED', 'Method not allowed.', [], ['Allow' => implode(', ', $allowed)]);
        }
        throw ApiException::notFound('Endpoint');
    }

    private static function controller(string $name, Connection $db): object
    {
        $logger = new ActivityLogger($db);
        $users = new UserRepository($db);
        $events = new EventRepository($db);
        return match ($name) {
            'auth' => new AuthController(new AuthService($db, $users, $logger)),
            'event' => new EventController(new EventService($db, $events, $logger), new HistoryService($events)),
            'history' => new HistoryController(new HistoryService($events)),
            'pdf' => new PdfController(new PdfService($db, $events, $logger)),
            'catalog' => new FoodCatalogController(new CatalogService($db, $logger)),
            'user' => new UserController(new UserService($db, $users, $logger)),
        };
    }
}
