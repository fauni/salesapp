import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../blocs/cart/cart_bloc.dart';
import '../../data/models/customer.dart';
import '../theme/app_colors.dart';
import '../widgets/app_scaffold.dart';
import '../widgets/initials_avatar.dart';
import '../items/widgets/warehouse_picker.dart';

/// New order — step 2: pick the order's warehouse (one per order, allowed
/// ones only). Comes right after the customer; the catalog then lists only
/// items with stock in this warehouse.
class WarehouseStepScreen extends StatefulWidget {
  final Customer customer;

  const WarehouseStepScreen({super.key, required this.customer});

  @override
  State<WarehouseStepScreen> createState() => _WarehouseStepScreenState();
}

class _WarehouseStepScreenState extends State<WarehouseStepScreen> {
  @override
  void initState() {
    super.initState();
    // Attach the chosen customer to the order being built.
    context.read<CartBloc>().add(CartCustomerSet(widget.customer));
  }

  @override
  Widget build(BuildContext context) {
    final selected = context.select((CartBloc b) => b.state.warehouse?.code);
    return AppScaffold(
      title: 'Nuevo pedido — Almacén',
      onBack: () => context.pop(),
      body: WarehouseSelectionView(
        selectedCode: selected,
        header: _customerHeader(),
        onSelected: (warehouse) async {
          final cart = context.read<CartBloc>();
          // Back here from the catalog with lines loaded: they all move.
          final current = cart.state.warehouse;
          if (current != null &&
              current.code != warehouse.code &&
              !cart.state.isEmpty &&
              !await confirmWarehouseChange(
                  context, warehouse, cart.state.count)) {
            return;
          }
          cart.add(CartWarehouseSet(warehouse));
          if (!context.mounted) return;
          context.push('/new-order/catalog');
        },
      ),
    );
  }

  Widget _customerHeader() {
    final c = widget.customer;
    return Row(
      children: [
        InitialsAvatar(source: c.name, size: 40),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(c.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                      color: AppColors.text1,
                      fontWeight: FontWeight.w700,
                      fontSize: 15)),
              Text('${c.code} · Elegí el almacén del pedido',
                  style:
                      GoogleFonts.inter(color: AppColors.text2, fontSize: 13)),
            ],
          ),
        ),
      ],
    );
  }
}
