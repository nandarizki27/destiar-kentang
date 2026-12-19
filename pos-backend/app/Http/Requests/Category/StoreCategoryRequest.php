<?php

namespace App\Http\Requests\Category;

use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class StoreCategoryRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true; // otorisasi ditangani middleware 'permission:category.create' di route
    }

    public function rules(): array
    {
        $storeId = $this->user()->store_id;

        return [
            'name' => [
                'required', 'string', 'max:100',
                Rule::unique('categories', 'name')->where('store_id', $storeId),
            ],
            'is_active' => ['sometimes', 'boolean'],
        ];
    }
}
