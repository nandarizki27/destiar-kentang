<?php

namespace App\Exceptions;

use Exception;

class InvalidWebhookSignatureException extends Exception
{
    public function __construct()
    {
        parent::__construct('Signature webhook tidak valid.');
    }
}
