<?php

namespace App\Http\Requests\CashierSession;

use Illuminate\Foundation\Http\FormRequest;

class CloseCashierSessionRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    public function rules(): array
    {
        return [
            'closing_balance' => ['required', 'integer', 'min:0'],
            'note' => ['nullable', 'string', 'max:255'],
        ];
    }

    public function messages(): array
    {
        return [
            'closing_balance.required' => 'Jumlah kas fisik saat tutup sesi wajib diisi.',
        ];
    }
}
