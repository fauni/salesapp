import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../data/models/warehouse.dart';
import '../../../data/network/api_error.dart';
import '../../../data/repositories/warehouse_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';

/// Opens a full-screen picker of the order's warehouse (allowed + active
/// ones, `GET /api/warehouses/allowed`). Returns the chosen [Warehouse], or
/// null if dismissed. Used by "Cambiar" in the catalog and the summary; the
/// new-order warehouse step embeds [WarehouseSelectionView] directly.
Future<Warehouse?> showWarehousePicker(
  BuildContext context, {
  String? selectedCode,
}) {
  return Navigator.of(context).push<Warehouse>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => Scaffold(
        backgroundColor: AppColors.bgPage,
        appBar: AppBar(
          backgroundColor: AppColors.primaryDeep,
          foregroundColor: Colors.white,
          title: Text(
            'Seleccionar almacén',
            style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.w700,
              fontSize: 18,
            ),
          ),
          leading: Builder(
            builder: (context) => IconButton(
              icon: const Icon(Icons.close_rounded),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
        ),
        body: Builder(
          builder: (context) => WarehouseSelectionView(
            selectedCode: selectedCode,
            onSelected: (w) => Navigator.of(context).pop(w),
          ),
        ),
      ),
    ),
  );
}

/// Confirms moving every cart line to [warehouse] (one warehouse per order).
Future<bool> confirmWarehouseChange(
    BuildContext context, Warehouse warehouse, int lineCount) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Cambiar almacén'),
      content: Text(
        'El pedido usa un solo almacén. '
        '${lineCount == 1 ? 'La línea cargada pasará' : 'Las $lineCount líneas cargadas pasarán'} '
        'al almacén ${warehouse.displayName}.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Cambiar'),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// Loads the allowed warehouses and lists them with a search box. Handles
/// loading / error (retry) / empty ("none enabled") states itself.
class WarehouseSelectionView extends StatefulWidget {
  final String? selectedCode;
  final ValueChanged<Warehouse> onSelected;

  /// Optional content above the search box (e.g. the chosen customer).
  final Widget? header;

  const WarehouseSelectionView({
    super.key,
    required this.onSelected,
    this.selectedCode,
    this.header,
  });

  @override
  State<WarehouseSelectionView> createState() => _WarehouseSelectionViewState();
}

class _WarehouseSelectionViewState extends State<WarehouseSelectionView> {
  final _searchController = TextEditingController();
  String _query = '';

  List<Warehouse>? _warehouses;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await context.read<WarehouseRepository>().listAllowed();
      if (!mounted) return;
      setState(() {
        _warehouses = list;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.message;
      });
    }
  }

  List<Warehouse> get _filtered {
    final q = _query.trim().toLowerCase();
    final all = _warehouses ?? const <Warehouse>[];
    if (q.isEmpty) return all;
    return all
        .where((w) =>
            w.code.toLowerCase().contains(q) ||
            w.name.toLowerCase().contains(q))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          decoration: const BoxDecoration(
            color: AppColors.card,
            border: Border(bottom: BorderSide(color: AppColors.line)),
          ),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.header != null) ...[
                widget.header!,
                const SizedBox(height: 12),
              ],
              _searchField(),
            ],
          ),
        ),
        Expanded(child: _body()),
      ],
    );
  }

  Widget _searchField() {
    return TextField(
      controller: _searchController,
      onChanged: (v) => setState(() => _query = v),
      decoration: InputDecoration(
        filled: true,
        fillColor: AppColors.bgPage,
        prefixIcon: const Icon(Icons.search_rounded, color: AppColors.text2),
        hintText: 'Buscar almacén por nombre o código',
        hintStyle: GoogleFonts.inter(color: AppColors.text3, fontSize: 14),
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
        ),
        suffixIcon: _query.isEmpty
            ? null
            : IconButton(
                icon: const Icon(Icons.clear_rounded),
                onPressed: () {
                  _searchController.clear();
                  setState(() => _query = '');
                },
              ),
      ),
    );
  }

  Widget _body() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return _message(
        icon: Icons.error_outline_rounded,
        title: _error!,
        action: TextButton(onPressed: _load, child: const Text('Reintentar')),
      );
    }
    if ((_warehouses ?? const []).isEmpty) {
      return _message(
        icon: Icons.warehouse_outlined,
        title: 'No hay almacenes habilitados',
        subtitle: 'Contactá al administrador.',
      );
    }
    final results = _filtered;
    if (results.isEmpty) {
      return _message(
        icon: Icons.search_off_rounded,
        title: 'Sin almacenes que coincidan',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      itemCount: results.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, i) => _WarehouseCard(
        warehouse: results[i],
        selected: results[i].code == widget.selectedCode,
        onTap: () => widget.onSelected(results[i]),
      ),
    );
  }

  Widget _message({
    required IconData icon,
    required String title,
    String? subtitle,
    Widget? action,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 44, color: AppColors.text3),
            const SizedBox(height: 10),
            Text(
              title,
              textAlign: TextAlign.center,
              style: GoogleFonts.plusJakartaSans(
                color: AppColors.text1,
                fontWeight: FontWeight.w600,
                fontSize: 15,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(color: AppColors.text2, fontSize: 13),
              ),
            ],
            if (action != null) ...[const SizedBox(height: 8), action],
          ],
        ),
      ),
    );
  }
}

class _WarehouseCard extends StatelessWidget {
  final Warehouse warehouse;
  final bool selected;
  final VoidCallback onTap;

  const _WarehouseCard({
    required this.warehouse,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final w = warehouse;
    final radius = BorderRadius.circular(AppRadius.md);

    // Material + InkWell so the ripple paints over the card background.
    return Material(
      color: selected ? AppColors.primaryTint : AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(
          color: selected ? AppColors.primary : AppColors.line,
          width: selected ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: selected ? AppColors.card : AppColors.positiveBg,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Icon(
                  Icons.warehouse_outlined,
                  size: 21,
                  color: selected ? AppColors.primary : AppColors.positive,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      w.displayName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        color: AppColors.text1,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        height: 1.25,
                      ),
                    ),
                    if (w.hasName) ...[
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppColors.lineSoft,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          w.code,
                          style: GoogleFonts.inter(
                            color: AppColors.text2,
                            fontWeight: FontWeight.w600,
                            fontSize: 11.5,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: selected ? AppColors.primary : AppColors.line,
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
