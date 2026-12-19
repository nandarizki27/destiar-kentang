<?php

namespace App\Http\Requests\Promotion;

use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class UpdatePromotionRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    public function rules(): array
    {
        $storeId = $this->user()->store_id;

        return [
            'name' => ['sometimes', 'required', 'string', 'max:150'],
            'scope' => ['sometimes', 'required', Rule::in(['order', 'product'])],
            'type' => ['sometimes', 'required', Rule::in(['percentage', 'fixed'])],
            'value' => [
                'sometimes',
                'required',
                'integer',
                'min:1',
                Rule::when($this->input('type') === 'percentage', ['max:100']),
            ],
            'min_purchase' => ['nullable', 'integer', 'min:0'],
            'max_discount' => [
                'nullable',
                'integer',
                'min:0',
                Rule::prohibitedIf($this->input('type') === 'fixed'),
            ],
            'start_date' => ['sometimes', 'required', 'date'],
            'end_date' => ['sometimes', 'required', 'date', 'after_or_equal:start_date'],
            'is_active' => ['sometimes', 'boolean'],
            'product_ids' => [
                Rule::requiredIf($this->input('scope') === 'product'),
                Rule::prohibitedIf($this->input('scope') === 'order'),
                'array',
                'min:1',
            ],
            'product_ids.*' => [
                'integer',
                Rule::exists('products', 'id')->where('store_id', $storeId),
            ],
        ];
    }

    public function messages(): array
    {
        return [
            'value.min' => 'Nilai diskon harus lebih dari 0.',
            'value.max' => 'Nilai diskon persentase tidak boleh melebihi 100%.',
            'max_discount.prohibited' => 'Maksimal diskon hanya boleh diisi jika tipe diskon adalah persentase.',
            'product_ids.required' => 'Pilih minimal 1 produk untuk promo dengan cakupan produk tertentu.',
            'product_ids.prohibited' => 'Pilihan produk tidak boleh diisi jika promo berlaku untuk seluruh transaksi.',
            'end_date.after_or_equal' => 'Tanggal berakhir tidak boleh sebelum tanggal mulai.',
        ];
    }
}