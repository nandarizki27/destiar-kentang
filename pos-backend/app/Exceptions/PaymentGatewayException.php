<?php

namespace App\Exceptions;

use Exception;

class PaymentGatewayException extends Exception
{
    public function __construct(string $gateway, string $reason)
    {
        parent::__construct("Gagal memproses pembayaran via {$gateway}: {$reason}");
    }
}
