<?php
declare(strict_types=1);

namespace VS\Controllers;

use VS\Http\Request;
use VS\Http\Response;
use VS\Services\EventService;
use VS\Services\HistoryService;

final class EventController
{
    public function __construct(private EventService $events, private HistoryService $history) {}

    public function index(Request $r): void { Response::json($this->history->all($r)); }
    public function create(Request $r): void { Response::json($this->events->create($r), 201); }
    public function show(Request $r): void { Response::json($this->events->get($r->params['id'])); }
    public function update(Request $r): void { Response::json($this->events->update($r, $r->params['id'])); }
    public function delete(Request $r): void { Response::json($this->events->delete($r, $r->params['id'])); }
}
