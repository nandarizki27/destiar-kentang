<?php

namespace App\Exceptions;

use Exception;

class CannotDeactivateSelfException extends Exception
{
    public function __construct()
    {
        parent::__construct('Anda tidak dapat menonaktifkan akun Anda sendiri.');
    }
}
