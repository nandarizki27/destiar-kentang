import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_exception.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../data/datasources/employee_management_remote_datasource.dart';
import '../../data/repositories/employee_management_repository_impl.dart';
import '../../domain/entities/managed_employee.dart';
import '../../domain/repositories/employee_management_repository.dart';

final Provider<EmployeeManagementRepository> employeeManagementRepositoryProvider =
    Provider<EmployeeManagementRepository>((ref) {
  return EmployeeManagementRepositoryImpl(EmployeeManagementRemoteDataSource(ref.read(dioClientProvider)));
});

class EmployeeManagementState {
  const EmployeeManagementState({
    this.items = const [],
    this.currentPage = 1,
    this.lastPage = 1,
    this.isLoading = false,
    this.errorMessage,
    this.search,
  });

  final List<ManagedEmployee> items;
  final int currentPage;
  final int lastPage;
  final bool isLoading;
  final String? errorMessage;
  final String? search;

  EmployeeManagementState copyWith({
    List<ManagedEmployee>? items,
    int? currentPage,
    int? lastPage,
    bool? isLoading,
    String? errorMessage,
    String? search,
  }) {
    return EmployeeManagementState(
      items: items ?? this.items,
      currentPage: currentPage ?? this.currentPage,
      lastPage: lastPage ?? this.lastPage,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage,
      search: search ?? this.search,
    );
  }
}

class EmployeeManagementNotifier extends StateNotifier<EmployeeManagementState> {
  EmployeeManagementNotifier(this._repository) : super(const EmployeeManagementState()) {
    load();
  }

  final EmployeeManagementRepository _repository;

  Future<void> load({int page = 1}) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final result = await _repository.getEmployees(page: page, search: state.search);
      state = state.copyWith(
        items: result.items,
        currentPage: result.currentPage,
        lastPage: result.lastPage,
        isLoading: false,
      );
    } on ApiException catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.message);
    }
  }

  void setSearch(String value) {
    state = state.copyWith(search: value.isEmpty ? null : value);
    load(page: 1);
  }

  Future<Map<String, String>?> create(EmployeeCreateInput input) async {
    try {
      await _repository.create(input);
      await load(page: 1);
      return null;
    } on ApiException catch (e) {
      return _extractErrors(e);
    }
  }

  Future<Map<String, String>?> update(int id, EmployeeUpdateInput input) async {
    try {
      await _repository.update(id, input);
      await load(page: state.currentPage);
      return null;
    } on ApiException catch (e) {
      return _extractErrors(e);
    }
  }

  /// "current" dibutuhkan untuk cek self-deactivation di UI sebelum request
  /// terkirim - backend juga menolak ini (422), tapi lebih baik dicegah
  /// duluan di sisi client supaya user tidak bingung kenapa gagal.
  Future<String?> deactivate(int id) async {
    try {
      await _repository.deactivate(id);
      await load(page: state.currentPage);
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  Map<String, String> _extractErrors(ApiException e) {
    if (e.validationErrors == null || e.validationErrors!.isEmpty) {
      return {'_general': e.message};
    }
    return e.validationErrors!.map((key, messages) => MapEntry(key, messages.first));
  }
}

final StateNotifierProvider<EmployeeManagementNotifier, EmployeeManagementState> employeeManagementProvider =
    StateNotifierProvider<EmployeeManagementNotifier, EmployeeManagementState>((ref) {
  return EmployeeManagementNotifier(ref.read(employeeManagementRepositoryProvider));
});
