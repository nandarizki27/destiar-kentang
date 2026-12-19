<?php

namespace App\Http\Requests\Product;

use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class StoreProductRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    public function rules(): array
    {
        $storeId = $this->user()->store_id;
        $maxKb = config('pos.upload.product_image_max_kb');
        $allowedMimes = implode(',', config('pos.upload.product_image_allowed_mimes'));

        return [
            'category_id' => [
                'required', 'integer',
                Rule::exists('categories', 'id')->where('store_id', $storeId),
            ],
            'name' => ['required', 'string', 'max:150'],
            'sku' => [
                'nullable', 'string', 'max:50',
                Rule::unique('products', 'sku')->where('store_id', $storeId),
            ],
            'price' => ['required', 'integer', 'min:0'],
            'cost_price' => ['nullable', 'integer', 'min:0'],
            'initial_stock' => ['nullable', 'integer', 'min:0'],
            'is_active' => ['sometimes', 'boolean'],
            // Validasi keamanan upload: batasi MIME type (bukan hanya ekstensi)
            // dan ukuran file, mencegah upload file berbahaya berkedok gambar.
            'image' => ['nullable', 'image', "mimes:{$allowedMimes}", "max:{$maxKb}"],
        ];
    }

    public function messages(): array
    {
        return [
            'category_id.exists' => 'Kategori tidak ditemukan.',
            'sku.unique' => 'SKU sudah digunakan produk lain.',
            'image.image' => 'File harus berupa gambar.',
            'image.max' => 'Ukuran gambar maksimal :max KB.',
        ];
    }
}
