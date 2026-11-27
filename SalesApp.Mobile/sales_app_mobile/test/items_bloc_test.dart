import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sales_app_mobile/blocs/items/items_bloc.dart';
import 'package:sales_app_mobile/data/models/item.dart';
import 'package:sales_app_mobile/data/models/items_page.dart';
import 'package:sales_app_mobile/data/repositories/item_repository.dart';

class _FakeItemRepo extends ItemRepository {
  final ItemsPage Function(String query, int page) handler;
  final List<String?> warehouseCalls = [];
  _FakeItemRepo(this.handler) : super(dio: Dio());

  @override
  Future<ItemsPage> search({
    String query = '',
    String? warehouseCode,
    int page = 1,
    int pageSize = 20,
  }) async {
    warehouseCalls.add(warehouseCode);
    return handler(query, page);
  }
}

Item _item(String code) => Item(code: code, name: 'Item $code');

void main() {
  test('search loads the first page and computes hasMore', () async {
    final repo = _FakeItemRepo((q, p) => ItemsPage(
          items: [_item('A'), _item('B')],
          page: p,
          pageSize: 20,
          totalCount: 3,
        ));
    final bloc = ItemsBloc(repo)..add(const ItemsSearchChanged(''));

    await bloc.stream.firstWhere((s) => s.status == ItemsStatus.success);

    expect(bloc.state.items.length, 2);
    expect(bloc.state.hasMore, isTrue);
    await bloc.close();
  });

  test('next page appends and stops when complete', () async {
    final repo = _FakeItemRepo((q, p) => p == 1
        ? ItemsPage(
            items: [_item('A'), _item('B')],
            page: 1,
            pageSize: 20,
            totalCount: 3)
        : ItemsPage(
            items: [_item('C')], page: 2, pageSize: 20, totalCount: 3));
    final bloc = ItemsBloc(repo)..add(const ItemsSearchChanged(''));
    await bloc.stream.firstWhere((s) => s.status == ItemsStatus.success);

    bloc.add(const ItemsNextPageRequested());
    await bloc.stream.firstWhere((s) => s.items.length == 3);

    expect(bloc.state.hasMore, isFalse);
    expect(bloc.state.items.map((i) => i.code), ['A', 'B', 'C']);
    await bloc.close();
  });

  test('searches in the order warehouse and re-runs when it changes',
      () async {
    final repo = _FakeItemRepo((q, p) =>
        ItemsPage(items: [_item('A')], page: p, pageSize: 20, totalCount: 1));
    final bloc = ItemsBloc(repo, warehouseCode: 'W01')
      ..add(const ItemsSearchChanged(''));
    await bloc.stream.firstWhere((s) => s.status == ItemsStatus.success);
    expect(repo.warehouseCalls, ['W01']);

    bloc.add(const ItemsWarehouseChanged('W02'));
    await bloc.stream.firstWhere(
        (s) => s.warehouseCode == 'W02' && s.status == ItemsStatus.success);

    expect(repo.warehouseCalls, ['W01', 'W02']);
    expect(bloc.state.page, 1);
    await bloc.close();
  });
}
