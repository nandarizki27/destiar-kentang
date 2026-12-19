<?php

namespace App\Http\Requests\Order;

use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class StoreOrderRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    public function rules(): array
    {
        $storeId = $this->user()->store_id;

        return [
            'items' => ['required', 'array', 'min:1'],
            'items.*.product_id' => [
                'required', 'integer',
                Rule::exists('products', 'id')->where('store_id', $storeId),
            ],
            'items.*.quantity' => ['required', 'integer', 'min:1'],

            'payment_method' => ['required', Rule::in(['cash', 'qris'])],

            // paid_amount cuma relevan untuk tunai (uang diterima di tempat).
            // Untuk QRIS, jumlah yang dibayar customer ditentukan oleh
            // payment gateway saat webhook masuk, bukan input dari kasir.
            'paid_amount' => ['required_if:payment_method,cash', 'nullable', 'integer', 'min:0'],

            'promotion_id' => [
                'nullable', 'integer',
                Rule::exists('promotions', 'id')->where('store_id', $storeId),
            ],
        ];
    }

    public function messages(): array
    {
        return [
            'items.required' => 'Minimal ada 1 produk dalam transaksi.',
            'items.*.product_id.exists' => 'Salah satu produk tidak ditemukan.',
            'payment_method.in' => 'Metode pembayaran harus "cash" atau "qris".',
            'paid_amount.required_if' => 'Jumlah pembayaran wajib diisi untuk pembayaran tunai.',
        ];
    }
}
