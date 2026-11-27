import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../data/models/cart_line.dart';
import '../../data/models/customer.dart';
import '../../data/models/order.dart';
import '../../data/models/warehouse.dart';

part 'cart_event.dart';
part 'cart_state.dart';

/// In-memory draft of the order being built (customer + lines). Lives for the
/// duration of the new-order flow; nothing is persisted (100% online).
class CartBloc extends Bloc<CartEvent, CartState> {
  CartBloc() : super(const CartState()) {
    on<CartCustomerSet>((event, emit) {
      emit(state.copyWith(customer: event.customer));
    });

    on<CartLineSaved>((event, emit) {
      // New/edited lines inherit the order-wide project/branch/warehouse.
      final line = event.line.copyWith(
        projectCode: state.projectCode,
        branchCode: state.branchCode,
        warehouseCode: state.warehouse?.code,
      );
      final lines = [...state.lines];
      final index = lines.indexWhere((l) => l.itemCode == line.itemCode);
      if (index >= 0) {
        lines[index] = line;
      } else {
        lines.add(line);
      }
      emit(state.copyWith(lines: lines));
    });

    on<CartLineRemoved>((event, emit) {
      emit(state.copyWith(
        lines: state.lines.where((l) => l.itemCode != event.itemCode).toList(),
      ));
    });

    on<CartCleared>((event, emit) {
      emit(CartState(customer: state.customer, warehouse: state.warehouse));
    });

    on<CartWarehouseSet>((event, emit) {
      final warehouse = event.warehouse;
      if (warehouse == null) {
        emit(state.copyWith(clearWarehouse: true));
        return;
      }
      final lines = [
        for (final l in state.lines)
          l.copyWith(
            warehouseCode: warehouse.code,
            keepProjectCode: true,
            keepBranchCode: true,
          ),
      ];
      emit(state.copyWith(lines: lines, warehouse: warehouse));
    });

    on<CartProjectSet>((event, emit) {
      final lines = [
        for (final l in state.lines)
          l.copyWith(projectCode: event.projectCode, keepBranchCode: true),
      ];
      emit(state.copyWith(
        lines: lines,
        projectCode: event.projectCode,
        clearProjectCode: event.projectCode == null,
      ));
    });

    on<CartBranchSet>((event, emit) {
      final lines = [
        for (final l in state.lines)
          l.copyWith(branchCode: event.branchCode, keepProjectCode: true),
      ];
      emit(state.copyWith(
        lines: lines,
        branchCode: event.branchCode,
        clearBranchCode: event.branchCode == null,
      ));
    });

    on<CartInitializedFromOrder>((event, emit) {
      final order = event.order;
      final customer = Customer(
        code: order.customerCode,
        name: order.customerName ?? order.customerCode,
      );
      final lines = [
        for (final l in order.lines)
          CartLine(
            itemCode: l.itemCode,
            itemName: l.description ?? l.itemCode,
            quantity: l.quantity,
            salesUnitOfMeasure: l.salesUnitOfMeasure,
            quantityInLiters: l.quantityInLiters,
            unitPrice: l.unitPrice,
            currency: l.currency,
            warehouseCode: l.warehouseCode,
            projectCode: l.projectCode,
            branchCode: l.branchCode,
          ),
      ];
      // One warehouse per order: keep the source's only if all its lines
      // share one. The name isn't on the order — the summary resolves it
      // against the allowed list (and clears it if no longer allowed).
      final codes = {
        for (final l in order.lines)
          if ((l.warehouseCode ?? '').isNotEmpty) l.warehouseCode!,
      };
      final allTagged =
          order.lines.every((l) => (l.warehouseCode ?? '').isNotEmpty);
      final warehouse = codes.length == 1 && allTagged
          ? Warehouse(code: codes.first, name: codes.first)
          : null;
      emit(CartState(customer: customer, lines: lines, warehouse: warehouse));
    });
  }
}
