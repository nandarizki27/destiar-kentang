<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Services\Report\ReportServiceInterface;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * @tags Dashboard
 */
class DashboardController extends Controller
{
    public function __construct(
        private readonly ReportServiceInterface $reportService,
    ) {
    }

    public function overview(Request $request): JsonResponse
    {
        $data = $this->reportService->dashboardOverview($request->user()->store_id);

        return response()->json([
            'message' => 'Berhasil mengambil ringkasan dashboard.',
            'data' => $data,
        ]);
    }
}
