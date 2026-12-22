<?php
declare(strict_types=1);

namespace VS\Controllers;

use VS\Http\Request;
use VS\Http\Response;
use VS\Repositories\UserRepository;
use VS\Services\AuthService;

final class AuthController
{
    public function __construct(private AuthService $auth) {}

    public function login(Request $r): void { Response::json($this->auth->login($r)); }
    public function logout(Request $r): void { Response::json($this->auth->logout($r)); }
    public function me(Request $r): void { Response::json(['user' => UserRepository::present($r->user)]); }
    public function changePassword(Request $r): void { Response::json($this->auth->changePassword($r)); }
    public function forgotPassword(Request $r): void { Response::json($this->auth->forgotPassword($r), 202); }
}
