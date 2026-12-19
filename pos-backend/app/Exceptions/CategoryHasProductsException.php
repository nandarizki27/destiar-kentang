<?php

namespace App\Exceptions;

use Exception;

class CategoryHasProductsException extends Exception
{
    public function __construct(int $productCount)
    {
        parent::__construct(
            "Kategori tidak bisa dihapus karena masih memiliki {$productCount} produk. Pindahkan atau hapus produk tersebut terlebih dahulu."
        );
    }
}
