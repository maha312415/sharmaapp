<?php
declare(strict_types=1);

namespace VS\Controllers;

use VS\Http\Request;
use VS\Http\Response;
use VS\Services\UserService;

final class UserController
{
    public function __construct(private UserService $users) {}

    public function index(Request $r): void { Response::json($this->users->list()); }
    public function show(Request $r): void { Response::json($this->users->get((int) $r->params['id'])); }
    public function create(Request $r): void { Response::json($this->users->create($r), 201); }
    public function update(Request $r): void { Response::json($this->users->update($r, (int) $r->params['id'])); }
    public function status(Request $r): void { Response::json($this->users->update($r, (int) $r->params['id'], ['is_active'])); }
    public function role(Request $r): void { Response::json($this->users->update($r, (int) $r->params['id'], ['role'])); }
    public function resetPassword(Request $r): void { Response::json($this->users->resetPassword($r, (int) $r->params['id'])); }
    public function resetRequests(Request $r): void { Response::json($this->users->resetRequests($r)); }
    public function completeReset(Request $r): void { Response::json($this->users->handleResetRequest($r, (int) $r->params['id'], true)); }
    public function rejectReset(Request $r): void { Response::json($this->users->handleResetRequest($r, (int) $r->params['id'], false)); }
    public function activity(Request $r): void { Response::json($this->users->activity($r)); }
}
