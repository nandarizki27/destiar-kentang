<?php

use Illuminate\Support\Facades\Route;
use App\Http\Controllers\ProductImageController;

Route::get('/', function () {
    return view('welcome');
});

Route::get('/images/products/{filename}', [ProductImageController::class, 'show']);