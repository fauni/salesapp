import 'package:flutter_test/flutter_test.dart';
import 'package:sales_app_mobile/blocs/cart/cart_bloc.dart';
import 'package:sales_app_mobile/data/models/cart_line.dart';
import 'package:sales_app_mobile/data/models/customer.dart';
import 'package:sales_app_mobile/data/models/order.dart';
import 'package:sales_app_mobile/data/models/warehouse.dart';

CartLine _line(String code, double qty, {double? price}) => CartLine(
      itemCode: code,
      itemName: 'Item $code',
      quantity: qty,
      unitPrice: price,
    );

void main() {
  test('totalLiters sums entered liters, ignoring regular lines', () {
    const state = CartState(lines: [
      CartLine(itemCode: 'A', itemName: 'A', quantity: 3, quantityInLiters: 30),
      CartLine(itemCode: 'B', itemName: 'B', quantity: 2, quantityInLiters: 10),
      CartLine(itemCode: 'C', itemName: 'C', quantity: 5),
    ]);
    expect(state.totalLiters, 40); // liters, not 3 + 2 + 5 quantities
  });

  test('saving lines adds, replaces by item code, and totals subtotals',
      () async {
    final bloc = CartBloc();
    bloc.add(const CartCustomerSet(Customer(code: 'C1', name: 'Cliente 1')));
    bloc.add(CartLineSaved(_line('A', 2, price: 10)));
    bloc.add(CartLineSaved(_line('B', 1, price: 5)));
    await pumpEventQueue();

    expect(bloc.state.count, 2);
    expect(bloc.state.total, 25); // 2*10 + 1*5
    expect(bloc.state.customer?.code, 'C1');

    // Saving the same item code replaces the line.
    bloc.add(CartLineSaved(_line('A', 5, price: 10)));
    await pumpEventQueue();
    expect(bloc.state.count, 2);
    expect(bloc.state.lineFor('A')?.quantity, 5);
    expect(bloc.state.total, 55); // 5*10 + 1*5

    bloc.add(const CartLineRemoved('A'));
    await pumpEventQueue();
    expect(bloc.state.count, 1);
    expect(bloc.state.lineFor('A'), isNull);
    await bloc.close();
  });

  test('clear keeps the customer but drops the lines', () async {
    final bloc = CartBloc();
    bloc.add(const CartCustomerSet(Customer(code: 'C1', name: 'Cliente 1')));
    bloc.add(CartLineSaved(_line('A', 1)));
    await pumpEventQueue();
    expect(bloc.state.count, 1);

    bloc.add(const CartCleared());
    await pumpEventQueue();
    expect(bloc.state.isEmpty, isTrue);
    expect(bloc.state.customer?.code, 'C1');
    await bloc.close();
  });

  test('lines inherit the order warehouse; changing it moves them all',
      () async {
    final bloc = CartBloc();
    bloc.add(const CartWarehouseSet(Warehouse(code: 'W1', name: 'Central')));
    bloc.add(CartLineSaved(_line('A', 1)));
    bloc.add(CartLineSaved(_line('B', 2)));
    await pumpEventQueue();
    expect(bloc.state.lines.map((l) => l.warehouseCode), ['W1', 'W1']);

    bloc.add(const CartWarehouseSet(Warehouse(code: 'W2', name: 'Norte')));
    await pumpEventQueue();
    expect(bloc.state.warehouse?.code, 'W2');
    expect(bloc.state.lines.map((l) => l.warehouseCode), ['W2', 'W2']);

    // Clearing keeps the warehouse.
    bloc.add(const CartCleared());
    await pumpEventQueue();
    expect(bloc.state.warehouse?.code, 'W2');
    await bloc.close();
  });

  Order order(List<String?> warehouses) => Order(
        id: 1,
        docNum: 1,
        customerCode: 'C1',
        status: 'approved',
        docTotal: 0,
        lines: [
          for (var i = 0; i < warehouses.length; i++)
            OrderLine(
              lineNum: i,
              itemCode: 'I$i',
              quantity: 1,
              lineTotal: 0,
              warehouseCode: warehouses[i],
            ),
        ],
      );

  test('duplicating keeps the warehouse only if all lines share one',
      () async {
    final bloc = CartBloc();
    bloc.add(CartInitializedFromOrder(order(['W1', 'W1'])));
    await pumpEventQueue();
    expect(bloc.state.warehouse?.code, 'W1');

    bloc.add(CartInitializedFromOrder(order(['W1', 'W2'])));
    await pumpEventQueue();
    expect(bloc.state.warehouse, isNull);

    bloc.add(CartInitializedFromOrder(order(['W1', null])));
    await pumpEventQueue();
    expect(bloc.state.warehouse, isNull);
    await bloc.close();
  });
}
