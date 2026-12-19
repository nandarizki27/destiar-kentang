<?php

namespace App\Http\Controllers\Api\V1;

use App\Models\Expense;
use App\Http\Controllers\Controller;
use App\Http\Requests\Expense\StoreExpenseRequest;
use App\Http\Resources\ExpenseResource;
use App\Services\Expense\ExpenseServiceInterface;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class ExpenseController extends Controller
{
    public function __construct(
        private readonly ExpenseServiceInterface $expenseService,
    ) {}

    /** Daftar pengeluaran pada sesi aktif kasir yang sedang login. */
    public function index(Request $request): JsonResponse
    {
        $expenses = $this->expenseService->listByActiveSession($request->user());

        return response()->json([
            'message' => 'Berhasil mengambil daftar pengeluaran.',
            'data'    => ExpenseResource::collection($expenses),
        ]);
    }

    public function store(StoreExpenseRequest $request): JsonResponse
    {
        $expense = $this->expenseService->create($request->user(), $request->validated());

        return response()->json([
            'message' => 'Pengeluaran berhasil dicatat.',
            'data'    => new ExpenseResource($expense),
        ], 201);
    }

    public function update(StoreExpenseRequest $request, Expense $expense): JsonResponse
    {
        // Pastikan hanya bisa mengedit pengeluaran miliknya / sesi yang masih aktif
        $expense->update($request->validated());

        return response()->json([
            'message' => 'Pengeluaran berhasil diperbarui.',
            'data' => new ExpenseResource($expense),
        ]);
    }

    public function destroy(Request $request, int $expense): JsonResponse
    {
        $this->expenseService->delete($request->user(), $expense);

        return response()->json(['message' => 'Pengeluaran berhasil dihapus.']);
    }
}
