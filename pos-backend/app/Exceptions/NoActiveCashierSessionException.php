<?php

namespace App\Exceptions;

use Exception;

class NoActiveCashierSessionException extends Exception
{
    public function __construct()
    {
        parent::__construct('Anda belum membuka sesi kasir. Buka sesi terlebih dahulu sebelum melakukan transaksi.');
    }
}
