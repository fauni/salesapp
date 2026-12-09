import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../blocs/sap_connection/sap_connection_bloc.dart';
import '../../data/models/sap_connection.dart';
import '../theme/app_colors.dart';
import '../widgets/app_scaffold.dart';
import '../widgets/gradient_button.dart';
import '../widgets/section_card.dart';
import '../widgets/status_message.dart';

/// Admin-only "Conexión SAP": the global Service Layer connection (URL,
/// company database, technical account). "Probar conexión" does a real SAP
/// login without saving; "Guardar" tests again on the backend and only saves
/// if it works — then every user switches to the new connection.
class SapConnectionScreen extends StatelessWidget {
  const SapConnectionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Conexión SAP',
      body: BlocBuilder<SapConnectionBloc, SapConnectionState>(
        buildWhen: (a, b) =>
            a.loadStatus != b.loadStatus ||
            (a.connection == null) != (b.connection == null),
        builder: (context, state) {
          switch (state.loadStatus) {
            case SapConnectionLoadStatus.loading:
              return const Center(child: CircularProgressIndicator());
            case SapConnectionLoadStatus.failure:
              return StatusMessage(
                icon: Icons.error_outline_rounded,
                title: state.message ?? 'No se pudo cargar la conexión',
                actionLabel: 'Reintentar',
                onAction: () => context
                    .read<SapConnectionBloc>()
                    .add(const SapConnectionStarted()),
              );
            case SapConnectionLoadStatus.loaded:
              return _SapConnectionForm(initial: state.connection!);
          }
        },
      ),
    );
  }
}

class _SapConnectionForm extends StatefulWidget {
  final SapConnection initial;
  const _SapConnectionForm({required this.initial});

  @override
  State<_SapConnectionForm> createState() => _SapConnectionFormState();
}

class _SapConnectionFormState extends State<_SapConnectionForm> {
  final _formKey = GlobalKey<FormState>();
  late final _baseUrlController =
      TextEditingController(text: widget.initial.baseUrl);
  late final _companyDbController =
      TextEditingController(text: widget.initial.companyDb);
  late final _usernameController =
      TextEditingController(text: widget.initial.username);
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  late String _documentType = widget.initial.documentType;

  @override
  void dispose() {
    _baseUrlController.dispose();
    _companyDbController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  SapConnectionValues? _values() {
    if (!_formKey.currentState!.validate()) return null;
    FocusScope.of(context).unfocus();
    final password = _passwordController.text;
    return SapConnectionValues(
      baseUrl: _baseUrlController.text.trim(),
      companyDb: _companyDbController.text.trim(),
      username: _usernameController.text.trim(),
      password: password.isEmpty ? null : password,
      documentType: _documentType,
    );
  }

  void _test() {
    final values = _values();
    if (values == null) return;
    context.read<SapConnectionBloc>().add(SapConnectionTestRequested(values));
  }

  Future<void> _save() async {
    final values = _values();
    if (values == null) return;
    final current =
        context.read<SapConnectionBloc>().state.connection ?? widget.initial;
    final typeChanged = current.documentType != _documentType;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Guardar conexión SAP'),
        content: Text(
            'Se probará la conexión y, si funciona, TODOS los usuarios '
            'pasarán a usarla de inmediato.'
            '${typeChanged ? '\n\nDesde ahora el app creará y listará '
                '${SapDocumentType.label(_documentType).toUpperCase()}. '
                'Los documentos del otro tipo dejarán de verse en el app '
                '(siguen en SAP).' : ''}'
            '\n\n¿Continuar?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    context.read<SapConnectionBloc>().add(SapConnectionSaveRequested(values));
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<SapConnectionBloc, SapConnectionState>(
      listenWhen: (p, c) => p.actionStatus != c.actionStatus,
      listener: (context, state) {
        switch (state.actionStatus) {
          case SapConnectionActionStatus.tested:
            _snack('Conexión correcta: SAP aceptó el inicio de sesión');
          case SapConnectionActionStatus.saved:
            _passwordController.clear();
            _snack('Conexión SAP guardada');
          case SapConnectionActionStatus.failure:
            _snack(state.message ?? 'No se pudo conectar con SAP');
          case SapConnectionActionStatus.idle:
          case SapConnectionActionStatus.testing:
          case SapConnectionActionStatus.saving:
            break;
        }
      },
      builder: (context, state) {
        final connection = state.connection ?? widget.initial;
        final updatedAt = connection.updatedAt;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (connection.warning != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.negative.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: AppColors.negative.withValues(alpha: 0.4)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.warning_amber_rounded,
                        color: AppColors.negative),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'No se pudieron leer el usuario y la contraseña SAP '
                        'guardados. Ingresalos de nuevo y guardá.',
                        style: GoogleFonts.inter(
                            color: AppColors.text1, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            Form(
              key: _formKey,
              child: SectionCard(
                title: 'Service Layer',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: _baseUrlController,
                      autocorrect: false,
                      keyboardType: TextInputType.url,
                      decoration: const InputDecoration(
                        labelText: 'URL del Service Layer',
                        hintText: 'https://servidor:50000/b1s/v1',
                        prefixIcon: Icon(Icons.link_rounded),
                      ),
                      validator: (v) {
                        final uri = Uri.tryParse(v?.trim() ?? '');
                        final ok = uri != null &&
                            uri.hasAuthority &&
                            (uri.scheme == 'http' || uri.scheme == 'https');
                        return ok
                            ? null
                            : 'Ingresá una URL válida (http/https)';
                      },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _companyDbController,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        labelText: 'Base de datos de la empresa',
                        prefixIcon: Icon(Icons.storage_rounded),
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Ingresá la base de datos'
                          : null,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _usernameController,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        labelText: 'Usuario SAP (cuenta técnica)',
                        prefixIcon: Icon(Icons.person_outline),
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Ingresá el usuario SAP'
                          : null,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      autocorrect: false,
                      decoration: InputDecoration(
                        labelText: connection.hasPassword
                            ? 'Contraseña SAP (vacío = no cambiar)'
                            : 'Contraseña SAP',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          icon: Icon(_obscurePassword
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined),
                          onPressed: () => setState(
                              () => _obscurePassword = !_obscurePassword),
                        ),
                      ),
                      validator: (v) =>
                          !connection.hasPassword && (v == null || v.isEmpty)
                              ? 'Ingresá la contraseña SAP'
                              : null,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            SectionCard(
              title: 'Documento de venta',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: _documentType,
                    decoration: const InputDecoration(
                      labelText: 'Documento que crea el app en SAP',
                      prefixIcon: Icon(Icons.description_outlined),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: SapDocumentType.orders,
                        child: Text('Orden de venta'),
                      ),
                      DropdownMenuItem(
                        value: SapDocumentType.quotations,
                        child: Text('Oferta de venta'),
                      ),
                    ],
                    onChanged: state.isBusy
                        ? null
                        : (v) => setState(
                            () => _documentType = v ?? _documentType),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Aplica a todos los usuarios. "Mis pedidos" muestra solo '
                    'documentos de este tipo.',
                    style:
                        GoogleFonts.inter(color: AppColors.text2, fontSize: 12.5),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Los usuarios con un "Usuario SAP" asignado siguen usando sus '
              'propias credenciales, pero con esta URL y base de datos.',
              style: GoogleFonts.inter(color: AppColors.text2, fontSize: 12.5),
            ),
            if (updatedAt != null) ...[
              const SizedBox(height: 4),
              Text(
                'Última modificación: '
                '${DateFormat('dd/MM/yyyy HH:mm').format(updatedAt.toLocal())}',
                style: GoogleFonts.inter(color: AppColors.text3, fontSize: 12),
              ),
            ],
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: state.isBusy ? null : _test,
              icon: state.actionStatus == SapConnectionActionStatus.testing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.wifi_tethering_rounded),
              label: const Text('Probar conexión'),
            ),
            const SizedBox(height: 12),
            GradientButton(
              label: 'Guardar',
              loading: state.actionStatus == SapConnectionActionStatus.saving,
              onPressed: state.isBusy ? null : _save,
            ),
          ],
        );
      },
    );
  }
}
