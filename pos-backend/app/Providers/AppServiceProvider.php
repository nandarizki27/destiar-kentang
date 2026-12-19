<?php

namespace App\Providers;

use App\Services\Auth\AuthService;
use App\Services\Auth\AuthServiceInterface;
use App\Services\ActivityLog\ActivityLogService;
use App\Services\ActivityLog\ActivityLogServiceInterface;
use App\Services\CashierSession\CashierSessionService;
use App\Services\CashierSession\CashierSessionServiceInterface;
use App\Services\Category\CategoryService;
use App\Services\Category\CategoryServiceInterface;
use App\Services\Employee\EmployeeService;
use App\Services\Employee\EmployeeServiceInterface;
use App\Services\Expense\ExpenseService;
use App\Services\Expense\ExpenseServiceInterface;
use App\Services\Notification\NotificationService;
use App\Services\Notification\NotificationServiceInterface;
use App\Services\Order\OrderService;
use App\Services\Order\OrderServiceInterface;
use App\Services\Payment\Contracts\PaymentGatewayInterface;
use App\Services\Payment\Gateways\MidtransGateway;
use App\Services\Payment\PaymentService;
use App\Services\Payment\PaymentServiceInterface;
use App\Services\Product\ProductService;
use App\Services\Product\ProductServiceInterface;
use App\Services\Promotion\PromotionService;
use App\Services\Promotion\PromotionServiceInterface;
use App\Services\Report\ReportService;
use App\Services\Report\ReportServiceInterface;
use App\Services\Stock\StockService;
use App\Services\Stock\StockServiceInterface;
use App\Services\Transaction\TransactionLogService;
use App\Services\Transaction\TransactionLogServiceInterface;
use App\Services\Webhook\WebhookService;
use App\Services\Webhook\WebhookServiceInterface;
use Illuminate\Cache\RateLimiting\Limit;
use Illuminate\Support\Facades\RateLimiter;
use Illuminate\Support\ServiceProvider;

class AppServiceProvider extends ServiceProvider
{
    public function register(): void
    {
        $this->app->bind(AuthServiceInterface::class, AuthService::class);
        $this->app->bind(CategoryServiceInterface::class, CategoryService::class);
        $this->app->bind(ProductServiceInterface::class, ProductService::class);
        $this->app->bind(StockServiceInterface::class, StockService::class);
        $this->app->bind(CashierSessionServiceInterface::class, CashierSessionService::class);
        $this->app->bind(OrderServiceInterface::class, OrderService::class);

        // Ganti binding ini saja jika suatu saat pindah/nambah gateway lain
        // (misal Xendit) - tidak ada bagian lain dari kode yang perlu disentuh.
        $this->app->bind(PaymentGatewayInterface::class, MidtransGateway::class);
        $this->app->bind(PaymentServiceInterface::class, PaymentService::class);
        $this->app->bind(WebhookServiceInterface::class, WebhookService::class);
        $this->app->bind(ReportServiceInterface::class, ReportService::class);
        $this->app->bind(PromotionServiceInterface::class, PromotionService::class);
        $this->app->bind(ActivityLogServiceInterface::class, ActivityLogService::class);
        $this->app->bind(NotificationServiceInterface::class, NotificationService::class);
        $this->app->bind(EmployeeServiceInterface::class, EmployeeService::class);
        $this->app->bind(TransactionLogServiceInterface::class, TransactionLogService::class);
        $this->app->bind(ExpenseServiceInterface::class, ExpenseService::class);
    }

    public function boot(): void
    {
        // Broadcasting auth route default Laravel pakai guard "web" (session
        // cookie) - tidak cocok untuk client kita (mobile/dashboard) yang
        // pakai Bearer token. Override eksplisit ke guard "sanctum".
        \Illuminate\Support\Facades\Broadcast::routes([
            'prefix' => 'api/v1',
            'middleware' => ['auth:sanctum'],
        ]);

        // Rate limit umum untuk seluruh endpoint API (grup middleware "api"
        // di bootstrap/app.php mereferensikan limiter ini). Batas 60 request/menit
        // per user (jika login) atau per IP (jika belum login), cukup longgar
        // untuk pemakaian normal aplikasi kasir tapi tetap melindungi dari abuse.
        RateLimiter::for('api', function ($request) {
            return Limit::perMinute(60)->by($request->user()?->id ?: $request->ip());
        });

        // Rate limit login: maksimal 5 percobaan per menit, dikunci per kombinasi
        // email + IP address. Ini mencegah brute-force tanpa mengunci user lain
        // yang memakai IP sama (misal 1 warung dengan banyak device).
        RateLimiter::for('login', function ($request) {
            $key = strtolower((string) $request->input('email')).'|'.$request->ip();

            return Limit::perMinute(5)->by($key)->response(function () {
                return response()->json([
                    'message' => 'Terlalu banyak percobaan login. Silakan coba lagi dalam 1 menit.',
                ], 429);
            });
        });

        // Rate limit khusus webhook (endpoint publik tanpa auth) - dikunci
        // per IP, cukup longgar karena Midtrans bisa mengirim beberapa
        // notifikasi berurutan untuk 1 transaksi (status update bertahap).
        RateLimiter::for('webhook', function ($request) {
            return Limit::perMinute(30)->by($request->ip());
        });
    }
}