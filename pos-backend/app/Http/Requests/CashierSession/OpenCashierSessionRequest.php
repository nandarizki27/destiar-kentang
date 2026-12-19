<?php

namespace App\Http\Requests\CashierSession;

use Illuminate\Foundation\Http\FormRequest;

class OpenCashierSessionRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    public function rules(): array
    {
        return [
            'opening_balance' => ['required', 'integer', 'min:0'],
        ];
    }

    public function messages(): array
    {
        return [
            'opening_balance.required' => 'Modal awal kas wajib diisi.',
        ];
    }
}
