<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Resources\ActivityLogResource;
use App\Services\ActivityLog\ActivityLogServiceInterface;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * @tags Activity Log
 */
class ActivityLogController extends Controller
{
    public function __construct(
        private readonly ActivityLogServiceInterface $activityLogService,
    ) {
    }

    public function index(Request $request): JsonResponse
    {
        $perPage = min(
            (int) $request->integer('per_page', config('pos.pagination.default_per_page')),
            config('pos.pagination.max_per_page'),
        );

        $logs = $this->activityLogService->list($request->user()->store_id, $perPage, [
            'user_id' => $request->integer('user_id') ?: null,
            'action' => $request->string('action')->value() ?: null,
            'date_from' => $request->string('date_from')->value() ?: null,
            'date_to' => $request->string('date_to')->value() ?: null,
        ]);

        return response()->json([
            'message' => 'Berhasil mengambil activity log.',
            'data' => ActivityLogResource::collection($logs),
            'meta' => [
                'current_page' => $logs->currentPage(),
                'last_page' => $logs->lastPage(),
                'total' => $logs->total(),
            ],
        ]);
    }
}
