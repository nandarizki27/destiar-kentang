<?php

namespace App\Exceptions;

use Exception;

class PromotionNotApplicableException extends Exception
{
    public function __construct(string $reason)
    {
        parent::__construct("Promo tidak dapat digunakan: {$reason}");
    }
}
