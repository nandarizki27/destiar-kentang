<?php

namespace App\Exceptions;

use Exception;
use Illuminate\Http\JsonResponse;

/**
 * Dilempar saat owner mencoba refund order yang tidak memenuhi syarat:
 * belum "paid", sudah "refunded"/"cancelled", atau metode bayarnya "cash".
 */
class OrderNotRefundableException extends Exception
{
    public function __construct(string $reason)
    {
        parent::__construct($reason);
    }

    public function render(): JsonResponse
    {
        return response()->json([
            'message' => $this->getMessage(),
        ], 422);
    }
}