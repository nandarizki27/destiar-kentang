<?php

namespace App\Http\Requests\Product;

use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class UpdateProductRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    public function rules(): array
    {
        $storeId = $this->user()->store_id;
        $productId = $this->route('product');
        $maxKb = config('pos.upload.product_image_max_kb');
        $allowedMimes = implode(',', config('pos.upload.product_image_allowed_mimes'));

        return [
            'category_id' => [
                'sometimes', 'required', 'integer',
                Rule::exists('categories', 'id')->where('store_id', $storeId),
            ],
            'name' => ['sometimes', 'required', 'string', 'max:150'],
            'sku' => [
                'nullable', 'string', 'max:50',
                Rule::unique('products', 'sku')->where('store_id', $storeId)->ignore($productId),
            ],
            'price' => ['sometimes', 'required', 'integer', 'min:0'],
            'cost_price' => ['nullable', 'integer', 'min:0'],
            'is_active' => ['sometimes', 'boolean'],
            'image' => ['nullable', 'image', "mimes:{$allowedMimes}", "max:{$maxKb}"],
        ];
    }
}
