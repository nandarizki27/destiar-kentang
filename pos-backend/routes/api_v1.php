<?php

use App\Http\Controllers\Api\V1\ActivityLogController;
use App\Http\Controllers\Api\V1\AuthController;
use App\Http\Controllers\Api\V1\BotCustomerController;
use App\Http\Controllers\Api\V1\BotOwnerController;
use App\Http\Controllers\Api\V1\CashierSessionController;
use App\Http\Controllers\Api\V1\CategoryController;
use App\Http\Controllers\Api\V1\DashboardController;
use App\Http\Controllers\Api\V1\EmployeeController;
use App\Http\Controllers\Api\V1\ExpenseController;
use App\Http\Controllers\Api\V1\NotificationController;
use App\Http\Controllers\Api\V1\OrderController;
use App\Http\Controllers\Api\V1\ProductController;
use App\Http\Controllers\Api\V1\PromotionController;
use App\Http\Controllers\Api\V1\ReportController;
use App\Http\Controllers\Api\V1\StockController;
use App\Http\Controllers\Api\V1\TransactionLogController;
use App\Http\Controllers\Api\V1\Webhooks\MidtransWebhookController;
use Illuminate\Support\Facades\Route;

/*
|--------------------------------------------------------------------------
| API v1 Routes
|--------------------------------------------------------------------------
*/

Route::prefix('auth')->group(function () {
    Route::post('login', [AuthController::class, 'login'])
        ->middleware('throttle:login');

    Route::middleware('auth:sanctum')->group(function () {
        Route::post('logout', [AuthController::class, 'logout']);
        Route::get('me', [AuthController::class, 'me']);
    });
});

Route::middleware('auth:sanctum')->group(function () {

    Route::prefix('categories')->group(function () {
        Route::middleware('permission:category.view')->group(function () {
            Route::get('/', [CategoryController::class, 'index']);
            Route::get('{category}', [CategoryController::class, 'show']);
        });
        Route::middleware('permission:category.create')->post('/', [CategoryController::class, 'store']);
        Route::middleware('permission:category.update')->match(['put', 'patch'], '{category}', [CategoryController::class, 'update']);
        Route::middleware('permission:category.delete')->delete('{category}', [CategoryController::class, 'destroy']);
    });

    Route::prefix('products')->group(function () {
        Route::middleware('permission:product.view')->group(function () {
            Route::get('/', [ProductController::class, 'index']);
            Route::get('{product}', [ProductController::class, 'show']);
        });
        Route::middleware('permission:product.create')->post('/', [ProductController::class, 'store']);
        Route::middleware('permission:product.update')->match(['put', 'patch', 'post'], '{product}', [ProductController::class, 'update']);
        Route::middleware('permission:product.delete')->delete('{product}', [ProductController::class, 'destroy']);

        Route::middleware('permission:stock.view')->get('{product}/stock/movements', [StockController::class, 'movements']);
        Route::middleware('permission:stock.adjust')->post('{product}/stock/adjust', [StockController::class, 'adjust']);
    });

    Route::prefix('cashier-sessions')->group(function () {
        Route::middleware('permission:cashier-session.open')->post('open', [CashierSessionController::class, 'open']);
        Route::middleware('permission:cashier-session.close')->post('close', [CashierSessionController::class, 'close']);
        Route::middleware('permission:cashier-session.view')->get('current', [CashierSessionController::class, 'current']);
        Route::middleware('permission:cashier-session.view')->get('summary', [CashierSessionController::class, 'summary']);
    });

    Route::middleware('permission:transaction.create')->prefix('expenses')->group(function () {
        Route::get('/', [ExpenseController::class, 'index']);
        Route::post('/', [ExpenseController::class, 'store']);
        Route::put('{expense}', [ExpenseController::class, 'update']);
        Route::delete('{expense}', [ExpenseController::class, 'destroy']);
    });

    Route::prefix('orders')->group(function () {
        Route::middleware('permission:transaction.create')->post('/', [OrderController::class, 'store']);
        Route::middleware('permission:transaction.view')->group(function () {
            Route::get('/', [OrderController::class, 'index']);
            // PERBAIKAN POIN 5: Diarahkan ke BotCustomerController::pollPaidWhatsAppOrders
            Route::get('whatsapp-paid-notifications', [BotCustomerController::class, 'pollPaidWhatsAppOrders']);
            Route::get('{order}', [OrderController::class, 'show']);
            Route::get('{order}/payment/status', [OrderController::class, 'paymentStatus']);
        });
        Route::middleware('permission:transaction.create')->post('{order}/cancel', [OrderController::class, 'cancel']);
        Route::middleware('permission:transaction.refund')->post('{order}/refund', [OrderController::class, 'refund']);
    });

    Route::middleware('permission:report.view')->group(function () {
        Route::get('dashboard/overview', [DashboardController::class, 'overview']);

        Route::prefix('reports')->group(function () {
            Route::get('summary', [ReportController::class, 'summary']);
            Route::get('sales-trend', [ReportController::class, 'salesTrend']);
            Route::get('top-products', [ReportController::class, 'topProducts']);
            Route::get('by-cashier', [ReportController::class, 'salesByCashier']);
        });

        Route::prefix('transaction-log')->group(function () {
            Route::get('/', [TransactionLogController::class, 'index']);
            Route::get('cashiers', [TransactionLogController::class, 'cashiers']);
            Route::post('{order}/refund', [TransactionLogController::class, 'refund']);
        });
    });

    Route::prefix('promotions')->group(function () {
        Route::middleware('permission:promotion.view')->group(function () {
            Route::get('/', [PromotionController::class, 'index']);
            Route::get('active', [PromotionController::class, 'active']);
            Route::get('{promotion}', [PromotionController::class, 'show']);
        });
        Route::middleware('permission:promotion.create')->post('/', [PromotionController::class, 'store']);
        Route::middleware('permission:promotion.update')->match(['put', 'patch'], '{promotion}', [PromotionController::class, 'update']);
        Route::middleware('permission:promotion.delete')->delete('{promotion}', [PromotionController::class, 'destroy']);
    });

    Route::middleware('permission:activity-log.view')->get('activity-logs', [ActivityLogController::class, 'index']);

    Route::prefix('employees')->group(function () {
        Route::middleware('permission:employee.view')->group(function () {
            Route::get('/', [EmployeeController::class, 'index']);
            Route::get('{employee}', [EmployeeController::class, 'show']);
        });
        Route::middleware('permission:employee.create')->post('/', [EmployeeController::class, 'store']);
        Route::middleware('permission:employee.update')->match(['put', 'patch'], '{employee}', [EmployeeController::class, 'update']);
        Route::middleware('permission:employee.delete')->delete('{employee}', [EmployeeController::class, 'destroy']);
    });

    Route::prefix('notifications')->group(function () {
        Route::get('/', [NotificationController::class, 'index']);
        Route::post('{notification}/read', [NotificationController::class, 'markAsRead']);
        Route::post('read-all', [NotificationController::class, 'markAllAsRead']);
    });
});

// Webhook Midtrans
Route::prefix('webhooks')->middleware('throttle:webhook')->group(function () {
    Route::post('midtrans', [MidtransWebhookController::class, 'handle']);
});

// Pintu masuk utama Webhook Fonnte (otomatis meneruskan ke n8n Customer atau Owner)
Route::post('/whatsapp/webhook', [BotCustomerController::class, 'handleWebhookRouter']);

// Endpoint Tools untuk n8n AI Agent
Route::prefix('bot')->group(function () {
    // Tools State Machine Pelanggan (Tahap 1 - 5 + Cek Status Pembayaran)
    Route::prefix('customer')->group(function () {
        Route::get('check-branch-status', [BotCustomerController::class, 'checkBranchStatus']);
        Route::get('menu-and-promo', [BotCustomerController::class, 'getMenuAndPromo']);
        Route::match(['get', 'post'], 'calculate-cart', [BotCustomerController::class, 'calculateCart']);
        Route::match(['get', 'post'], 'generate-qris', [BotCustomerController::class, 'generateQris']);
        Route::match(['get', 'post'], 'check-payment-status', [BotCustomerController::class, 'checkPaymentStatus']);
        Route::match(['get', 'post'], 'sync-orders', [BotCustomerController::class, 'syncPendingWhatsAppOrders']);
    });

    // Tools State Machine Owner
    Route::prefix('owner')->group(function () {
        Route::match(['get', 'post'], 'branches', [BotOwnerController::class, 'getBranches']);
        Route::match(['get', 'post'], 'cashiers', [BotOwnerController::class, 'getCashiers']);
        Route::match(['get', 'post'], 'sales-report', [BotOwnerController::class, 'getSalesReport']);
        Route::match(['get', 'post'], 'generate-report-file', [BotOwnerController::class, 'generateReportFile']);
        Route::match(['get', 'post'], 'stock-info', [BotOwnerController::class, 'getStockInfo']);
        Route::match(['get', 'post'], 'update-stock', [BotOwnerController::class, 'updateStock']);
        Route::match(['get', 'post'], 'check-low-stock', [BotOwnerController::class, 'checkAndNotifyLowStockToOwner']);
        Route::get('download/{filename}', [BotOwnerController::class, 'downloadReportFile'])
            ->where('filename', '.*')
            ->withoutMiddleware([\App\Http\Middleware\SecurityHeaders::class]);
    });
});