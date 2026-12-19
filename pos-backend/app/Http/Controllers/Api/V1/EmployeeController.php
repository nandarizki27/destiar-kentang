<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Requests\Employee\StoreEmployeeRequest;
use App\Http\Requests\Employee\UpdateEmployeeRequest;
use App\Http\Resources\EmployeeResource;
use App\Services\Employee\EmployeeServiceInterface;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use OpenApi\Attributes as OA;

/**
 * @tags Employee
 */
class EmployeeController extends Controller
{
    public function __construct(
        private readonly EmployeeServiceInterface $employeeService,
    ) {
    }

    /**
     * Memastikan hanya owner dari toko yang dapat mengelola data kasir.
     */
    private function authorizeOwner(Request $request): void
    {
        if (! $request->user() || ! $request->user()->hasRole('owner')) {
            abort(403, 'Akses ditolak. Hanya Owner yang diizinkan mengelola data karyawan.');
        }
    }

    #[OA\Get(
        path: '/employees',
        summary: 'Daftar karyawan kasir di toko',
        security: [['sanctum' => []]],
        parameters: [
            new OA\Parameter(name: 'search', in: 'query', schema: new OA\Schema(type: 'string')),
        ],
        responses: [new OA\Response(response: 200, description: 'Berhasil')]
    )]
    public function index(Request $request): JsonResponse
    {
        $this->authorizeOwner($request);

        $perPage = min(
            (int) $request->integer('per_page', config('pos.pagination.default_per_page')),
            config('pos.pagination.max_per_page'),
        );

        $employees = $this->employeeService->list(
            $request->user()->store_id,
            $perPage,
            $request->string('search')->value() ?: null,
        );

        return response()->json([
            'message' => 'Berhasil mengambil daftar karyawan.',
            'data' => EmployeeResource::collection($employees),
            'meta' => [
                'current_page' => $employees->currentPage(),
                'last_page' => $employees->lastPage(),
                'total' => $employees->total(),
            ],
        ]);
    }

    #[OA\Post(
        path: '/employees',
        summary: 'Menambahkan akun kasir baru (hanya owner)',
        security: [['sanctum' => []]],
        requestBody: new OA\RequestBody(
            required: true,
            content: new OA\JsonContent(
                required: ['name', 'email', 'password'],
                properties: [
                    new OA\Property(property: 'name', type: 'string', example: 'Kasir Baru'),
                    new OA\Property(property: 'email', type: 'string', example: 'kasir2@demo.test'),
                    new OA\Property(property: 'password', type: 'string', example: 'password123'),
                    new OA\Property(property: 'branch_name', type: 'string', example: 'Cabang Utama'),
                    new OA\Property(property: 'phone', type: 'string', example: '08123456789'),
                    new OA\Property(property: 'address', type: 'string', example: 'Jl. Syuhada Raya'),
                ]
            )
        ),
        responses: [
            new OA\Response(response: 201, description: 'Karyawan berhasil ditambahkan'),
            new OA\Response(response: 422, description: 'Validasi gagal'),
        ]
    )]
    public function store(StoreEmployeeRequest $request): JsonResponse
    {
        $this->authorizeOwner($request);

        $employee = $this->employeeService->create($request->user(), $request->validated());

        return response()->json([
            'message' => 'Karyawan berhasil ditambahkan.',
            'data' => new EmployeeResource($employee),
        ], 201);
    }

    #[OA\Get(
        path: '/employees/{employee}',
        summary: 'Detail karyawan (hanya owner)',
        security: [['sanctum' => []]],
        parameters: [new OA\Parameter(name: 'employee', in: 'path', required: true, schema: new OA\Schema(type: 'integer'))],
        responses: [new OA\Response(response: 200, description: 'Berhasil')]
    )]
    public function show(Request $request, int $employee): JsonResponse
    {
        $this->authorizeOwner($request);

        $result = $this->employeeService->find($employee, $request->user()->store_id);

        return response()->json([
            'message' => 'Berhasil mengambil detail karyawan.',
            'data' => new EmployeeResource($result),
        ]);
    }

    #[OA\Put(
        path: '/employees/{employee}',
        summary: 'Memperbarui data karyawan (hanya owner)',
        security: [['sanctum' => []]],
        parameters: [new OA\Parameter(name: 'employee', in: 'path', required: true, schema: new OA\Schema(type: 'integer'))],
        responses: [new OA\Response(response: 200, description: 'Berhasil diperbarui')]
    )]
    public function update(UpdateEmployeeRequest $request, int $employee): JsonResponse
    {
        $this->authorizeOwner($request);

        $result = $this->employeeService->update($request->user(), $employee, $request->validated());

        return response()->json([
            'message' => 'Data karyawan berhasil diperbarui.',
            'data' => new EmployeeResource($result),
        ]);
    }

    #[OA\Delete(
        path: '/employees/{employee}',
        summary: 'Menonaktifkan karyawan (hanya owner)',
        security: [['sanctum' => []]],
        parameters: [new OA\Parameter(name: 'employee', in: 'path', required: true, schema: new OA\Schema(type: 'integer'))],
        responses: [
            new OA\Response(response: 200, description: 'Berhasil dinonaktifkan'),
            new OA\Response(response: 422, description: 'Tidak bisa menonaktifkan akun sendiri'),
        ]
    )]
    public function destroy(Request $request, int $employee): JsonResponse
    {
        $this->authorizeOwner($request);

        $result = $this->employeeService->deactivate($request->user(), $employee);

        return response()->json([
            'message' => 'Karyawan berhasil dinonaktifkan.',
            'data' => new EmployeeResource($result),
        ]);
    }
}