<?php

namespace App\Exceptions;

use Exception;

class ActiveCashierSessionExistsException extends Exception
{
    public function __construct()
    {
        parent::__construct('Anda masih memiliki sesi kasir yang aktif. Tutup sesi tersebut terlebih dahulu sebelum membuka sesi baru.');
    }
}
