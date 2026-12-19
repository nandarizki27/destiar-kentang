<?php

namespace App\Exceptions;

use Exception;

class InsufficientPaymentException extends Exception
{
    public function __construct(int $total, int $paidAmount)
    {
        parent::__construct("Jumlah pembayaran (Rp{$paidAmount}) kurang dari total belanja (Rp{$total}).");
    }
}
