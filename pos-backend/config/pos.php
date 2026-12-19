<?php

return [

    'stock' => [
        // Default batas minimum stok sebelum dianggap "menipis", dipakai
        // saat produk baru dibuat tanpa nilai min_stock_alert eksplisit.
        'default_min_stock_alert' => (int) env('POS_DEFAULT_MIN_STOCK_ALERT', 5),
    ],

    'upload' => [
        'product_image_disk' => env('POS_PRODUCT_IMAGE_DISK', 'public'),
        'product_image_max_kb' => (int) env('POS_PRODUCT_IMAGE_MAX_KB', 2048),
        'product_image_allowed_mimes' => ['jpg', 'jpeg', 'png', 'webp'],
    ],

    'pagination' => [
        'default_per_page' => (int) env('POS_DEFAULT_PER_PAGE', 10),
        'max_per_page' => (int) env('POS_MAX_PER_PAGE', 100),
    ],

];
