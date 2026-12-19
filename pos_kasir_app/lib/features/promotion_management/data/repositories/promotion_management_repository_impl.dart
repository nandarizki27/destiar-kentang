import '../../domain/entities/managed_promotion.dart';
import '../../domain/repositories/promotion_management_repository.dart';
import '../datasources/promotion_management_remote_datasource.dart';

class PromotionManagementRepositoryImpl implements PromotionManagementRepository {
  PromotionManagementRepositoryImpl(this._remoteDataSource);
  final PromotionManagementRemoteDataSource _remoteDataSource;

  @override
  Future<({List<ManagedPromotion> items, int currentPage, int lastPage})> getPromotions({int page = 1}) async {
    final result = await _remoteDataSource.getPromotions(page: page);
    return (items: result.items.map((m) => m.toEntity()).toList(), currentPage: result.currentPage, lastPage: result.lastPage);
  }

  @override
  Future<ManagedPromotion> create(PromotionInput input) async { final model = await _remoteDataSource.create(input); return model.toEntity(); }

  @override
  Future<ManagedPromotion> update(int id, PromotionInput input) async { final model = await _remoteDataSource.update(id, input); return model.toEntity(); }

  @override
  Future<void> delete(int id) => _remoteDataSource.delete(id);
}
