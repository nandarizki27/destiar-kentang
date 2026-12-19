<?php

namespace App\Http\Resources;

use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

class OrderResource extends JsonResource
{
    /**
     * Transform the resource into an array.
     *
     * @return array<string, mixed>
     */
    public function toArray(Request $request): array
    {
        // Brand utama dari Toko, Cabang & kontak diprioritaskan dari Kasir
        $brandName = $this->store?->name ?? 'VECTRA POS';
        $branchName = ! empty($this->cashier?->branch_name) ? $this->cashier->branch_name : '';
        $storeAddress = ! empty($this->cashier?->address) 
            ? $this->cashier->address 
            : ($this->store?->address ?? '');
        $storePhone = ! empty($this->cashier?->phone) 
            ? $this->cashier->phone 
            : ($this->store?->phone ?? '');

        return [
            'id' => $this->id,
            'order_number' => $this->order_number,
            'queue_number' => (int) ($this->queue_number ?? 1),
            'subtotal' => (int) $this->subtotal,
            'discount' => (int) $this->discount,
            'promotion_name' => $this->whenLoaded('promotion', fn () => $this->promotion?->name),
            'tax' => (int) $this->tax,
            'total' => (int) $this->total,
            'payment_method' => $this->payment_method,
            'status' => $this->status,
            'refund_reason' => $this->refund_reason,
            'refunded_at' => $this->refunded_at?->toIso8601String(),
            'paid_amount' => $this->paid_amount !== null ? (int) $this->paid_amount : null,
            'change_amount' => $this->change_amount !== null ? (int) $this->change_amount : null,
            'paid_at' => $this->paid_at?->toIso8601String(),
            'created_at' => $this->created_at?->toIso8601String(),

            // Data Mitra & Cabang untuk Header Struk
            'store' => [
                'id' => $this->store?->id ?? $this->store_id,
                'brand_name' => $brandName,
                'branch_name' => $branchName,
                'address' => $storeAddress,
                'phone' => $storePhone,
            ],

            // Data Kasir
            'cashier' => [
                'id' => $this->cashier?->id ?? $this->cashier_id,
                'name' => $this->cashier?->name ?? 'Kasir',
                'branch_name' => $this->cashier?->branch_name,
                'phone' => $this->cashier?->phone,
                'address' => $this->cashier?->address,
            ],

            // Sesi Kasir
            'cashier_session_id' => $this->cashier_session_id,

            // Daftar Item & Pembayaran
            'items' => OrderItemResource::collection($this->whenLoaded('items', $this->items)),
            'payment' => $this->whenLoaded('payments', fn () => $this->payments->isNotEmpty()
                ? new PaymentResource($this->payments->last())
                : null
            ),
        ];
    }
}