<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Requests\Report\ReportFilterRequest;
use App\Services\Report\ReportServiceInterface;
use Illuminate\Http\JsonResponse;

/**
 * @tags Report
 */
class ReportController extends Controller
{
    public function __construct(
        private readonly ReportServiceInterface $reportService,
    ) {
    }

    public function summary(ReportFilterRequest $request): JsonResponse
    {
        $cashierId = $request->filled('cashier_id') ? (int) $request->integer('cashier_id') : null;

        $data = $this->reportService->salesSummary(
            $request->user()->store_id,
            $request->dateFrom(),
            $request->dateTo(),
            $cashierId,
        );

        return response()->json([
            'message' => 'Berhasil mengambil ringkasan penjualan.',
            'data' => $data,
        ]);
    }

    public function salesTrend(ReportFilterRequest $request): JsonResponse
    {
        $cashierId = $request->filled('cashier_id') ? (int) $request->integer('cashier_id') : null;

        $data = $this->reportService->salesTrend(
            $request->user()->store_id,
            $request->dateFrom(),
            $request->dateTo(),
            $cashierId,
        );

        return response()->json([
            'message' => 'Berhasil mengambil tren penjualan.',
            'data' => $data,
        ]);
    }

    public function topProducts(ReportFilterRequest $request): JsonResponse
    {
        $limit = min((int) $request->integer('limit', 10), 50);
        $cashierId = $request->filled('cashier_id') ? (int) $request->integer('cashier_id') : null;

        $data = $this->reportService->topProducts(
            $request->user()->store_id,
            $request->dateFrom(),
            $request->dateTo(),
            $limit,
            $cashierId,
        );

        return response()->json([
            'message' => 'Berhasil mengambil produk terlaris.',
            'data' => $data,
        ]);
    }

    public function salesByCashier(ReportFilterRequest $request): JsonResponse
    {
        $cashierId = $request->filled('cashier_id') ? (int) $request->integer('cashier_id') : null;

        $data = $this->reportService->salesByCashier(
            $request->user()->store_id,
            $request->dateFrom(),
            $request->dateTo(),
            $cashierId,
        );

        return response()->json([
            'message' => 'Berhasil mengambil performa penjualan per kasir.',
            'data' => $data,
        ]);
    }
}