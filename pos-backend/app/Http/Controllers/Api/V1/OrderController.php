<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Requests\Order\StoreOrderRequest;
use App\Http\Resources\OrderResource;
use App\Http\Resources\PaymentResource;
use App\Repositories\Contracts\CashierSessionRepositoryInterface;
use App\Services\Order\OrderServiceInterface;
use Carbon\Carbon;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * @tags Order
 */
class OrderController extends Controller
{
    public function __construct(
        private readonly OrderServiceInterface $orderService,
        private readonly CashierSessionRepositoryInterface $cashierSessionRepository,
    ) {
    }

    public function store(StoreOrderRequest $request): JsonResponse
    {
        $order = $this->orderService->checkout(
            cashier: $request->user(),
            items: $request->validated('items'),
            paymentMethod: $request->validated('payment_method'),
            paidAmount: $request->validated('paid_amount'),
            promotionId: $request->validated('promotion_id'),
        );

        return response()->json([
            'message' => 'Transaksi berhasil.',
            'data' => new OrderResource($order),
        ], 201);
    }

    public function index(Request $request): JsonResponse
    {
        $perPage = min(
            (int) $request->integer('per_page', config('pos.pagination.default_per_page')),
            config('pos.pagination.max_per_page'),
        );

        $user = $request->user();

        // Kasir hanya boleh melihat transaksinya sendiri, meskipun secara
        // permission dia punya akses 'transaction.view'. Owner (yang punya
        // role 'owner') bisa melihat semua transaksi di toko. Ini mencegah
        // satu kasir melihat performa penjualan kasir lain.
        $cashierIdFilter = $user->hasRole('owner')
            ? ($request->integer('cashier_id') ?: null)
            : $user->id;

        $cashierSessionIdFilter = null;

        // Kasir bisa minta riwayat dibatasi hanya transaksi sesi yang sedang
        // berjalan (dipakai layar Riwayat Transaksi kasir - lihat
        // orderHistoryProvider di Flutter, yang selalu kirim session_only=true
        // untuk kasir). Owner tidak terpengaruh - laporan owner tetap lintas
        // sesi, jadi param ini diabaikan kalau ownere yang minta.
        //
        // Pakai hasRole('owner') negatif (bukan hasRole('cashier')) supaya
        // konsisten dengan pengecekan $cashierIdFilter tepat di atas - kalau
        // nanti ada role lain selain owner/cashier, perilakunya tetap sama
        // di kedua tempat.
        if ($request->boolean('session_only') && ! $user->hasRole('owner')) {
            // Pakai CashierSessionRepository yang sudah ada (findActiveByUser),
            // bukan query CashierSession:: langsung, supaya konsisten dengan
            // cara CashierSessionService mencari sesi aktif di tempat lain.
            $activeSession = $this->cashierSessionRepository->findActiveByUser($user->id);

            // Kasir minta riwayat sesi tapi belum/tidak sedang buka sesi ->
            // kembalikan daftar kosong daripada error atau data lintas sesi.
            if (! $activeSession) {
                return response()->json([
                    'message' => 'Berhasil mengambil daftar transaksi.',
                    'data' => [],
                    'meta' => ['current_page' => 1, 'last_page' => 1, 'total' => 0],
                ]);
            }

            $cashierSessionIdFilter = $activeSession->id;
        }

        $orders = $this->orderService->list($user->store_id, $perPage, [
            'cashier_id' => $cashierIdFilter,
            'cashier_session_id' => $cashierSessionIdFilter,
            'status' => $request->string('status')->value() ?: null,
            'date_from' => $request->string('date_from')->value() ?: null,
            'date_to' => $request->string('date_to')->value() ?: null,
        ]);

        return response()->json([
            'message' => 'Berhasil mengambil daftar transaksi.',
            'data' => OrderResource::collection($orders),
            'meta' => [
                'current_page' => $orders->currentPage(),
                'last_page' => $orders->lastPage(),
                'total' => $orders->total(),
            ],
        ]);
    }

    public function show(Request $request, int $order): JsonResponse
    {
        $user = $request->user();
        $result = $this->orderService->find($order, $user->store_id);

        if (! $user->hasRole('owner') && $result->cashier_id !== $user->id) {
            abort(403, 'Anda tidak memiliki akses ke transaksi ini.');
        }

        return response()->json([
            'message' => 'Berhasil mengambil detail transaksi.',
            'data' => new OrderResource($result),
        ]);
    }

    /**
     * Polling manual status pembayaran QRIS - dipakai kasir app selama
     * menunggu customer scan & bayar, sebagai fallback sebelum realtime
     * (WebSocket/Reverb) masuk di Milestone 5.
     */
    public function paymentStatus(Request $request, int $order): JsonResponse
    {
        $user = $request->user();
        $result = $this->orderService->find($order, $user->store_id);

        if (! $user->hasRole('owner') && $result->cashier_id !== $user->id) {
            abort(403, 'Anda tidak memiliki akses ke transaksi ini.');
        }

        $payment = $result->payments->last();

        // Evaluasi apakah pembayaran masih pending dan sudah lewat masa berlaku (expired)
        if ($result->status === 'pending' && $payment && $payment->status === 'pending') {
            if ($payment->expired_at && Carbon::now()->greaterThanOrEqualTo($payment->expired_at)) {
                $payment->update(['status' => 'expired']);
                $result->update(['status' => 'cancelled']);
                $result->refresh();
                $payment->refresh();
            }
        }

        return response()->json([
            'message' => 'Berhasil mengambil status pembayaran.',
            'data' => [
                'order_status' => $result->status,
                'payment' => $payment ? new PaymentResource($payment) : null,
            ],
        ]);
    }

    public function cancel(Request $request, int $order): JsonResponse
    {
        $user = $request->user();
        $targetOrder = $this->orderService->find($order, $user->store_id);

        if (! $user->hasRole('owner') && $targetOrder->cashier_id !== $user->id) {
            abort(403, 'Anda tidak memiliki akses ke transaksi ini.');
        }

        if ($targetOrder->status !== 'pending') {
            return response()->json([
                'message' => 'Hanya transaksi pending yang dapat dibatalkan.',
            ], 422);
        }

        $payment = $targetOrder->payments->last();
        if ($payment && $payment->status === 'pending') {
            $payment->update(['status' => 'failed']);
        }

        $cancelledOrder = $this->orderService->markAsCancelled($targetOrder);

        return response()->json([
            'message' => 'Pesanan berhasil dibatalkan.',
            'data' => new OrderResource($cancelledOrder),
        ]);
    }
}