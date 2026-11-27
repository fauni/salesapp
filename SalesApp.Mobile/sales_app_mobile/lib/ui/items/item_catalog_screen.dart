import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../blocs/cart/cart_bloc.dart';
import '../../blocs/items/items_bloc.dart';
import '../../data/models/item.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_scaffold.dart';
import '../widgets/elevated_search_bar.dart';
import '../widgets/status_message.dart';
import 'widgets/cart_pill.dart';
import 'widgets/item_grid_tile.dart';
import 'widgets/item_tile.dart';
import 'widgets/line_config_sheet.dart';
import 'widgets/warehouse_picker.dart';

/// New order — step 3: item catalog for the order's warehouse (customer and
/// warehouse already in the CartBloc). Lists only items with stock in that
/// warehouse. Search + infinite scroll, tap an item to configure its line,
/// floating cart pill to review the in-progress order.
class ItemCatalogScreen extends StatefulWidget {
  /// Route the floating cart pill pushes to review the order. Defaults to the
  /// normal new-order summary; "Duplicar pedido" passes its own summary route
  /// so the pill stays inside that flow instead.
  final String summaryRoute;

  const ItemCatalogScreen({
    super.key,
    this.summaryRoute = '/new-order/summary',
  });

  @override
  State<ItemCatalogScreen> createState() => _ItemCatalogScreenState();
}

class _ItemCatalogScreenState extends State<ItemCatalogScreen> {
  final _scrollController = ScrollController();
  final _searchController = TextEditingController();
  bool _isGrid = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  /// "Cambiar" almacén: one warehouse per order, so with lines in the cart
  /// confirm first — they all move to the new warehouse.
  Future<void> _changeWarehouse() async {
    final cartBloc = context.read<CartBloc>();
    final itemsBloc = context.read<ItemsBloc>();
    final current = cartBloc.state.warehouse;
    final picked =
        await showWarehousePicker(context, selectedCode: current?.code);
    if (!mounted || picked == null || picked.code == current?.code) return;

    final count = cartBloc.state.count;
    if (count > 0) {
      final ok = await confirmWarehouseChange(context, picked, count);
      if (!ok) return;
    }
    cartBloc.add(CartWarehouseSet(picked));
    itemsBloc.add(ItemsWarehouseChanged(picked.code));
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 300) {
      context.read<ItemsBloc>().add(const ItemsNextPageRequested());
    }
  }

  Future<void> _configureLine(Item item) async {
    final cart = context.read<CartBloc>();
    final result = await showLineConfigSheet(
      context,
      item: item,
      existing: cart.state.lineFor(item.code),
    );
    if (result is LineSaved) {
      cart.add(CartLineSaved(result.line));
    } else if (result is LineRemoved) {
      cart.add(CartLineRemoved(item.code));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartBloc>().state;
    // Cold deep link (or a lost flow): no customer/warehouse to work with.
    if (cart.customer == null || cart.warehouse == null) {
      return AppScaffold(
        title: 'Catálogo',
        onBack: () => context.go('/new-order'),
        body: StatusMessage(
          icon: Icons.warehouse_outlined,
          title: 'Elegí un cliente y un almacén primero',
          actionLabel: 'Empezar pedido',
          onAction: () => context.go('/new-order'),
        ),
      );
    }
    return AppScaffold(
      title: 'Catálogo',
      onBack: () => context.pop(),
      actions: [
        IconButton(
          tooltip: _isGrid ? 'Ver como lista' : 'Ver como cuadrícula',
          icon: Icon(_isGrid
              ? Icons.view_list_rounded
              : Icons.grid_view_rounded),
          onPressed: () => setState(() => _isGrid = !_isGrid),
        ),
      ],
      body: Stack(
        children: [
          Column(
            children: [
              _searchHeader(),
              Expanded(child: _list()),
            ],
          ),
          _cartPill(),
        ],
      ),
    );
  }

  Widget _searchHeader() {
    return Container(
      color: AppColors.bgPage,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(
        children: [
          ElevatedSearchBar(
            controller: _searchController,
            hintText: 'Buscar ítem por nombre o código',
            onChanged: (q) =>
                context.read<ItemsBloc>().add(ItemsSearchChanged(q)),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Flexible(
                child: BlocBuilder<CartBloc, CartState>(
                  buildWhen: (a, b) => a.warehouse != b.warehouse,
                  builder: (context, cart) => _WarehouseChip(
                    label: cart.warehouse?.displayName ?? '—',
                    onTap: _changeWarehouse,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              BlocBuilder<ItemsBloc, ItemsState>(
                buildWhen: (a, b) =>
                    a.totalCount != b.totalCount || a.status != b.status,
                builder: (context, state) {
                  if (state.status != ItemsStatus.success) {
                    return const SizedBox.shrink();
                  }
                  return Text(
                    '${state.totalCount} ítem(s)',
                    style: const TextStyle(
                        color: AppColors.text2, fontSize: 12),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _list() {
    return BlocBuilder<ItemsBloc, ItemsState>(
      builder: (context, state) {
        switch (state.status) {
          case ItemsStatus.loading:
            return const Center(child: CircularProgressIndicator());
          case ItemsStatus.failure:
            return StatusMessage(
              icon: Icons.error_outline_rounded,
              title: state.error ?? 'No se pudieron cargar los ítems',
              actionLabel: 'Reintentar',
              onAction: () =>
                  context.read<ItemsBloc>().add(ItemsSearchChanged(state.query)),
            );
          case ItemsStatus.success:
            if (state.items.isEmpty) {
              final title = state.query.isNotEmpty
                  ? 'Sin resultados para "${state.query}"'
                  : 'No hay ítems con stock en este almacén';
              return StatusMessage(
                icon: Icons.inventory_2_outlined,
                title: title,
              );
            }
            final cart = context.watch<CartBloc>().state;
            final hasCart = !cart.isEmpty;
            return _isGrid
                ? _grid(state, cart, hasCart)
                : _listView(state, cart, hasCart);
        }
      },
    );
  }

  Widget _listView(ItemsState state, CartState cart, bool hasCart) {
    return ListView.separated(
      controller: _scrollController,
      padding: EdgeInsets.fromLTRB(16, 8, 16, hasCart ? 96 : 24),
      itemCount: state.items.length + (state.loadingMore ? 1 : 0),
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        if (i >= state.items.length) return _loadingMore();
        final item = state.items[i];
        final line = cart.lineFor(item.code);
        return ItemTile(
          item: item,
          inCartQuantity: line?.quantity,
          onTap: () => _configureLine(item),
        );
      },
    );
  }

  Widget _grid(ItemsState state, CartState cart, bool hasCart) {
    return GridView.builder(
      controller: _scrollController,
      padding: EdgeInsets.fromLTRB(16, 8, 16, hasCart ? 96 : 24),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 0.72,
      ),
      itemCount: state.items.length + (state.loadingMore ? 1 : 0),
      itemBuilder: (context, i) {
        if (i >= state.items.length) return _loadingMore();
        final item = state.items[i];
        final line = cart.lineFor(item.code);
        return ItemGridTile(
          item: item,
          inCartQuantity: line?.quantity,
          onTap: () => _configureLine(item),
        );
      },
    );
  }

  Widget _loadingMore() => const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(child: CircularProgressIndicator()),
      );

  Widget _cartPill() {
    return BlocBuilder<CartBloc, CartState>(
      builder: (context, cart) {
        if (cart.isEmpty) return const SizedBox.shrink();
        return Positioned(
          left: 16,
          right: 16,
          bottom: 16,
          child: CartPill(
            count: cart.count,
            total: cart.total,
            onTap: () => context.push(widget.summaryRoute),
          ),
        );
      },
    );
  }
}

/// The order's warehouse as a filled pill with a "Cambiar" affordance.
class _WarehouseChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _WarehouseChip({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: AppColors.primary,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            boxShadow: AppShadows.card,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.warehouse_outlined,
                  size: 18, color: Colors.white),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                'Cambiar',
                style: TextStyle(
                  color: Colors.white70,
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                  decoration: TextDecoration.underline,
                  decorationColor: Colors.white70,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
