<?php

namespace App\Exceptions;

use Exception;

/**
 * Dilempar ketika user atau store terkait dalam status nonaktif.
 * Dipisah dari ValidationException karena secara semantik ini
 * bukan error validasi input, melainkan otorisasi akses (403),
 * bukan kesalahan kredensial (401/422).
 */
class AccountInactiveException extends Exception
{
    public function __construct(string $message = 'Akun atau toko Anda sedang tidak aktif. Silakan hubungi pemilik toko.')
    {
        parent::__construct($message);
    }
}
