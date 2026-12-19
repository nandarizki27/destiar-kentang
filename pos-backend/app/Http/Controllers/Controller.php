<?php

namespace App\Http\Controllers;

use OpenApi\Attributes as OA;

#[OA\Info(
    version: '1.0.0',
    title: 'POS Cimol Stick Kentang API',
    description: 'REST API untuk aplikasi kasir mobile dan dashboard owner.'
)]
#[OA\Server(url: '/api/v1', description: 'API v1')]
#[OA\SecurityScheme(
    securityScheme: 'sanctum',
    type: 'http',
    scheme: 'bearer',
    bearerFormat: 'Sanctum Personal Access Token',
    description: 'Kirim token dari endpoint /auth/login sebagai header: Authorization: Bearer {token}'
)]
abstract class Controller
{
    //
}
