<?php

return [

    /*
    |--------------------------------------------------------------------------
    | Cross-Origin Resource Sharing (CORS) Configuration
    |--------------------------------------------------------------------------
    |
    | CORS relevan terutama untuk client berbasis BROWSER (dashboard owner
    | kalau dibangun sebagai web app). Aplikasi mobile Flutter TIDAK terikat
    | kebijakan CORS (itu mekanisme browser, bukan HTTP secara umum), jadi
    | pembatasan ini murni untuk melindungi endpoint dari diakses domain
    | web yang tidak diinginkan.
    |
    */

    'paths' => [
        'api/*', 
        'broadcasting/auth', 
        'storage/*',
        'storage/products/*',
    ],

    'allowed_methods' => ['*'],

    // Diambil dari .env, pisahkan dengan koma untuk multiple origin.
    // Contoh: CORS_ALLOWED_ORIGINS=https://dashboard.cimolstick.com,https://admin.cimolstick.com
    // JANGAN pakai '*' di production - itu mengizinkan SEMUA origin manapun
    // membaca response API kita lewat browser (termasuk situs yang tidak dikenal).
    'allowed_origins' => array_filter(explode(',', env('CORS_ALLOWED_ORIGINS', ''))) ?: (
        env('APP_ENV') === 'local' ? ['*'] : []
    ),

    'allowed_origins_patterns' => [],

    'allowed_headers' => ['*'],

    'exposed_headers' => [],

    'max_age' => 0,

    'supports_credentials' => false,

];
