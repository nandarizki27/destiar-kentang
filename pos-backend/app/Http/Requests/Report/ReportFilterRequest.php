<?php

namespace App\Http\Requests\Report;

use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Validator;

class ReportFilterRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    public function rules(): array
    {
        return [
            'date_from'  => ['nullable', 'date'],
            'date_to'    => ['nullable', 'date', 'after_or_equal:date_from'],
            'cashier_id' => ['nullable', 'integer', 'exists:users,id'],
            'limit'      => ['nullable', 'integer', 'min:1', 'max:50'],
        ];
    }

    /**
     * Default 30 hari terakhir kalau tidak diisi - dashboard tetap
     * menampilkan data berguna tanpa memaksa owner mengisi filter dulu.
     */
    public function dateFrom(): string
    {
        return $this->validated('date_from') ?? now()->subDays(29)->toDateString();
    }

    public function dateTo(): string
    {
        return $this->validated('date_to') ?? now()->toDateString();
    }

    public function withValidator(Validator $validator): void
    {
        $validator->after(function (Validator $validator) {
            $from = $this->input('date_from');
            $to = $this->input('date_to');

            if ($from && $to && now()->parse($from)->diffInDays(now()->parse($to)) > 366) {
                $validator->errors()->add('date_to', 'Rentang tanggal maksimal 1 tahun.');
            }
        });
    }
}