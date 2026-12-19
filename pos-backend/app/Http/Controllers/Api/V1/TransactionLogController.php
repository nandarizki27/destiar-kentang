<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Resources\OrderResource;
use App\Services\Transaction\TransactionLogServiceInterface;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * @tags Transaction Log
 */
class TransactionLogController extends Controller
{
    public function __construct(
        private readonly TransactionLogServiceInterface $transactionLogService,
    ) {
    }

    public function index(Request $request): JsonResponse
    {
        $perPage = min(
            (int) $request->integer('per_page', config('pos.pagination.default_per_page')),
            config('pos.pagination.max_per_page'),
        );

        $user = $request->user();

        $orders = $this->transactionLogService->list($user->store_id, $perPage, [
            'status' => $request->string('status')->value() ?: null,
            'payment_method' => $request->string('payment_method')->value() ?: null,
            'cashier_id' => $request->integer('cashier_id') ?: null,
            'search' => $request->string('search')->value() ?: null,
            'date_from' => $request->string('date_from')->value() ?: null,
            'date_to' => $request->string('date_to')->value() ?: null,
        ]);

        return response()->json([
            'message' => 'Berhasil mengambil log transaksi.',
            'data' => OrderResource::collection($orders),
            'meta' => [
                'current_page' => $orders->currentPage(),
                'last_page' => $orders->lastPage(),
                'total' => $orders->total(),
                'per_page' => $perPage,
            ],
        ]);
    }

    /**
     * Daftar kasir yang pernah bertransaksi di store ini - dipakai populate
     * dropdown filter "Semua Kasir" di layar Log Transaksi.
     */
    public function cashiers(Request $request): JsonResponse
    {
        $cashiers = $this->transactionLogService->listCashiers($request->user()->store_id);

        return response()->json([
            'message' => 'Berhasil mengambil daftar kasir.',
            'data' => $cashiers->map(fn ($cashier) => [
                'id' => $cashier->id,
                'name' => !empty($cashier->branch_name)
                    ? "{$cashier->name} ({$cashier->branch_name})"
                    : $cashier->name,
                'branch_name' => $cashier->branch_name ?? null,
            ]),
        ]);
    }

    public function refund(Request $request, int $order): JsonResponse
    {
        $refundedOrder = $this->transactionLogService->refund(
            actor: $request->user(),
            orderId: $order,
            reason: $request->string('reason')->value() ?: null,
        );

        return response()->json([
            'message' => 'Refund berhasil diproses.',
            'data' => new OrderResource($refundedOrder),
        ]);
    }
}