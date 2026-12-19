<?php

namespace App\Services\Payment\Gateways;

use App\Exceptions\PaymentGatewayException;
use App\Models\Order;
use App\Services\Payment\Contracts\PaymentGatewayInterface;
use Carbon\Carbon;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;

class MidtransGateway implements PaymentGatewayInterface
{
    private string $serverKey;
    private string $baseUrl;

    public function __construct()
    {
        $this->serverKey = config('services.midtrans.server_key');
        $this->baseUrl = config('services.midtrans.is_production')
            ? 'https://api.midtrans.com'
            : 'https://api.sandbox.midtrans.com';
    }

    public function chargeQris(Order $order): array
    {
        $payload = [
            'payment_type' => 'qris',
            'transaction_details' => [
                'order_id' => $order->order_number,
                'gross_amount' => $order->total,
            ],
            'qris' => [
                'acquirer' => 'gopay',
            ],
        ];

        $response = Http::withBasicAuth($this->serverKey, '')
            ->acceptJson()
            ->post("{$this->baseUrl}/v2/charge", $payload);

        if ($response->failed()) {
            Log::error('Midtrans charge failed', [
                'order_number' => $order->order_number,
                'response' => $response->json(),
            ]);

            throw new PaymentGatewayException('Midtrans', $response->json('status_message') ?? 'Unknown error');
        }

        $data = $response->json();

        $qrUrl = collect($data['actions'] ?? [])
            ->firstWhere('name', 'generate-qr-code')['url'] ?? null;

        return [
            'gateway_ref_id' => $data['transaction_id'],
            'qr_string' => $data['qr_string'] ?? null,
            'qr_url' => $qrUrl,
            'raw_response' => $data,
            // Simpan waktu sesuai zona waktu Indonesia (WIB) tanpa konversi ke UTC
            'expired_at' => isset($data['expiry_time'])
                ? Carbon::createFromFormat('Y-m-d H:i:s', $data['expiry_time'], 'Asia/Jakarta')
                : null,
        ];
    }

    public function verifySignature(array $payload): bool
    {
        $expected = hash('sha512',
            $payload['order_id'].
            $payload['status_code'].
            $payload['gross_amount'].
            $this->serverKey
        );

        return hash_equals($expected, $payload['signature_key'] ?? '');
    }

    public function normalizeStatus(array $payload): string
    {
        $status = $payload['transaction_status'] ?? null;

        return match ($status) {
            'capture', 'settlement' => 'paid',
            'pending' => 'pending',
            'deny', 'cancel', 'failure' => 'failed',
            'expire' => 'expired',
            'refund', 'partial_refund' => 'refunded',
            default => 'pending',
        };
    }

    public function name(): string
    {
        return 'midtrans';
    }

    public function refund(Order $order, ?string $reason = null): array
    {
        $payload = array_filter([
            'refund_key' => "refund-{$order->order_number}",
            'reason' => $reason,
        ]);

        $response = Http::withBasicAuth($this->serverKey, '')
            ->acceptJson()
            ->post("{$this->baseUrl}/v2/{$order->order_number}/refund", $payload);

        $data = $response->json();

        if ($response->failed() || ($data['status_code'] ?? null) !== '200') {
            Log::error('Midtrans refund failed', [
                'order_number' => $order->order_number,
                'response' => $data,
            ]);

            throw new PaymentGatewayException('Midtrans', $data['status_message'] ?? 'Permintaan refund ditolak.');
        }

        return [
            'transaction_status' => $data['transaction_status'],
            'refund_amount' => $data['refund_amount'] ?? null,
            'raw_response' => $data,
        ];
    }

    public function cancel(Order $order): array
    {
        try {
            $serverKey = config('midtrans.server_key', env('MIDTRANS_SERVER_KEY'));
            $isProduction = config('midtrans.is_production', env('MIDTRANS_IS_PRODUCTION', false));

            $baseUrl = $isProduction
                ? 'https://api.midtrans.com'
                : 'https://api.sandbox.midtrans.com';

            // Untuk QRIS, gunakan endpoint /v2/{order_id}/expire agar QR code segera kedaluwarsa
            $response = Http::withBasicAuth($serverKey, '')
                ->withHeaders([
                    'Accept' => 'application/json',
                    'Content-Type' => 'application/json',
                ])
                ->post("{$baseUrl}/v2/{$order->order_number}/expire");

            $data = $response->json() ?? [];

            Log::info("Midtrans expire response for #{$order->order_number}:", $data);

            return [
                'transaction_status' => $data['transaction_status'] ?? 'expire',
                'raw_response' => $data,
            ];
        } catch (\Exception $e) {
            Log::warning("Midtrans expire failed for order #{$order->order_number}: " . $e->getMessage());

            return [
                'transaction_status' => 'expire',
                'raw_response' => ['message' => $e->getMessage()],
            ];
        }
    }
}