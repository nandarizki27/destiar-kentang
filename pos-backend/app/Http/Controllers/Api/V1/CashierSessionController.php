<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Requests\CashierSession\CloseCashierSessionRequest;
use App\Http\Requests\CashierSession\OpenCashierSessionRequest;
use App\Http\Resources\CashierSessionResource;
use App\Services\CashierSession\CashierSessionServiceInterface;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * @tags Cashier Session
 */
class CashierSessionController extends Controller
{
    public function __construct(
        private readonly CashierSessionServiceInterface $cashierSessionService,
    ) {
    }

    public function open(OpenCashierSessionRequest $request): JsonResponse
    {
        $session = $this->cashierSessionService->open(
            user: $request->user(),
            openingBalance: $request->validated('opening_balance'),
        );

        return response()->json([
            'message' => 'Sesi kasir berhasil dibuka.',
            'data' => new CashierSessionResource($session),
        ], 201);
    }

    public function close(CloseCashierSessionRequest $request): JsonResponse
    {
        $session = $this->cashierSessionService->close(
            user: $request->user(),
            closingBalance: $request->validated('closing_balance'),
            note: $request->validated('note'),
        );

        return response()->json([
            'message' => 'Sesi kasir berhasil ditutup.',
            'data' => new CashierSessionResource($session),
        ]);
    }

    public function current(Request $request): JsonResponse
    {
        $session = $this->cashierSessionService->current($request->user());

        return response()->json([
            'message' => $session ? 'Sesi kasir sedang aktif.' : 'Tidak ada sesi kasir yang aktif.',
            'data' => $session ? new CashierSessionResource($session) : null,
        ]);
    }

    /**
     * Ringkasan penjualan sesi aktif (Modal Awal, Penjualan Cash, Penjualan
     * QRIS, Total Penjualan, Kas Seharusnya) — dipakai layar Tutup Sesi
     * sebelum kasir memasukkan kas fisik aktual.
     */
    public function summary(Request $request): JsonResponse
    {
        $summary = $this->cashierSessionService->getSessionSummary($request->user());

        return response()->json(['data' => $summary]);
    }
}