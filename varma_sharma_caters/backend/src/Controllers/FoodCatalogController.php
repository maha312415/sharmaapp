<?php
declare(strict_types=1);

namespace VS\Controllers;

use VS\Http\Request;
use VS\Http\Response;
use VS\Services\CatalogService;

final class FoodCatalogController
{
    public function __construct(private CatalogService $catalog) {}

    public function index(Request $r): void { Response::json($this->catalog->list($r)); }
    public function create(Request $r): void { Response::json($this->catalog->save($r, null), 201); }
    public function update(Request $r): void { Response::json($this->catalog->save($r, (int) $r->params['id'])); }
    public function status(Request $r): void { Response::json($this->catalog->setStatus($r, (int) $r->params['id'])); }
}
