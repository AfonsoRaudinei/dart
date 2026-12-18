import 'dart:math' as math;

import 'package:soloforte_app/core/contracts/i_occurrence_access_reader_provider.dart';
import 'package:flutter/material.dart';
import 'package:soloforte_app/ui/theme/premium/design_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/layout_constants.dart';
import '../../core/contracts/i_producer_invite_writer.dart';
import '../../core/ui/sheets/solo_forte_sheet_visuals.dart';
import '../../core/ui/sheets/soloforte_sheet.dart';
import '../../core/utils/user_facing_error.dart';
import '../../modules/produtor/data/producer_link_models.dart';
import '../../modules/consultoria/clients/presentation/providers/clients_providers.dart';
import '../../modules/produtor/data/producer_link_repository.dart';
import '../../modules/produtor/data/shared_consultant_cadastro_materializer.dart';
import 'shared_clients/shared_clients_section.dart';
import '../screens/map/layers/linked_consultant_field_layer.dart';

/// Linha curta na lista Clientes. O campo do código só aparece quando a
/// pessoa tem um código para colar.
class ConsultantReceiveCodeRow extends StatelessWidget {
  const ConsultantReceiveCodeRow({super.key});

  @override
  Widget build(BuildContext context) {
    final accent = context.themeAccent;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Semantics(
        button: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(PremiumTokens.borderRadiusSm),
          onTap: () => showSoloForteSheet<void>(
            context: context,
            builder: (sheetContext) => Padding(
              padding: EdgeInsets.only(
                // Acima do botão flutuante e do teclado.
                bottom: math.max(
                  kFabSafeArea +
                      MediaQuery.viewPaddingOf(sheetContext).bottom +
                      8,
                  MediaQuery.viewInsetsOf(sheetContext).bottom + 16,
                ),
              ),
              child: const SingleChildScrollView(
                child: ConsultantReceiveCodeCard(),
              ),
            ),
          ),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(PremiumTokens.borderRadiusSm),
            ),
            child: Row(
              children: [
                Icon(Icons.vpn_key_outlined, size: 18, color: accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Recebi um código de outro consultor',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: context.premiumTextPrimary,
                    ),
                  ),
                ),
                Icon(
                  Icons.chevron_right,
                  size: 20,
                  color: context.premiumTextTertiary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class ConsultantReceiveCodeCard extends ConsumerStatefulWidget {
  const ConsultantReceiveCodeCard({super.key});

  @override
  ConsumerState<ConsultantReceiveCodeCard> createState() =>
      _ConsultantReceiveCodeCardState();
}

class _ConsultantReceiveCodeCardState
    extends ConsumerState<ConsultantReceiveCodeCard> {
  final _tokenController = TextEditingController();
  var _submitting = false;
  String? _message;
  var _success = false;

  @override
  void dispose() {
    _tokenController.dispose();
    super.dispose();
  }

  Future<void> _accept() async {
    final token = _tokenController.text.trim();
    if (token.isEmpty || _submitting) return;
    setState(() {
      _submitting = true;
      _message = null;
      _success = false;
    });
    try {
      await ref.read(producerLinkRepositoryProvider).acceptToken(token);
      _tokenController.clear();
      if (!mounted) return;
      ref.invalidate(linkedConsultantMapClientsProvider);
      ref.invalidate(occurrenceShareClientIdsProvider);
      ref.invalidate(clientsListProvider);
      ref.invalidate(materializedSharedSourceIdsProvider);
      setState(() {
        _success = true;
        _message = 'Vínculo aceito. O cadastro entra na sua lista de clientes.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _success = false;
        _message = error is FormatException
            ? error.message
            : error is SharedCadastroCopyAfterAcceptException
            ? SharedCadastroCopyAfterAcceptException.message
            : userFacingError(error, action: 'Não foi possível vincular');
      });
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Receber cliente',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: SoloForteSheetVisuals.of(context).titleColor,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Cole o código que outro consultor enviou.',
            style: TextStyle(
              fontSize: 14,
              color: SoloForteSheetVisuals.of(context).subtitleColor,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _tokenController,
            minLines: 1,
            maxLines: 3,
            decoration: const InputDecoration(
              hintText: 'Cole o código ou a mensagem',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              style: FilledButton.styleFrom(
                // Tonal explícito: o tonal padrão usa o secundário (verde
                // escuro) com texto escuro, ilegível no tema verde.
                backgroundColor: Theme.of(
                  context,
                ).colorScheme.primary.withValues(alpha: 0.14),
                foregroundColor: Theme.of(context).colorScheme.primary,
                elevation: 0,
              ),
              onPressed: _submitting ? null : _accept,
              child: Text(_submitting ? 'Vinculando…' : 'Vincular'),
            ),
          ),
          if (_message != null)
            Text(
              _message!,
              style: TextStyle(
                color: _success
                    ? const Color(0xFF1B7F3A)
                    : const Color(0xFFFF3B30),
              ),
            ),
        ],
      ),
    );
  }
}

Future<void> showConsultantShareAcceptDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (_) => const _ConsultantShareAcceptDialog(),
  );
}

class _ConsultantShareAcceptDialog extends ConsumerStatefulWidget {
  const _ConsultantShareAcceptDialog();

  @override
  ConsumerState<_ConsultantShareAcceptDialog> createState() =>
      _ConsultantShareAcceptDialogState();
}

class _ConsultantShareAcceptDialogState
    extends ConsumerState<_ConsultantShareAcceptDialog> {
  final _tokenController = TextEditingController();
  var _submitting = false;
  Object? _error;
  List<ProducerLinkedClient> _links = const [];

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _tokenController.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    try {
      final links = await ref
          .read(producerLinkRepositoryProvider)
          .loadLinkedConsultantData();
      if (!mounted) return;
      setState(() => _links = links);
    } catch (_) {}
  }

  Future<void> _accept() async {
    final token = _tokenController.text.trim();
    if (token.isEmpty || _submitting) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await ref.read(producerLinkRepositoryProvider).acceptToken(token);
      _tokenController.clear();
      ref.invalidate(clientsListProvider);
      ref.invalidate(materializedSharedSourceIdsProvider);
      await _reload();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Receber dados'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Cole o código ou a mensagem de outro consultor. Você vê só o que ele marcou, em leitura.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _tokenController,
              minLines: 1,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Código',
                border: OutlineInputBorder(),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error is FormatException
                    ? (_error! as FormatException).message
                    : _error is SharedCadastroCopyAfterAcceptException
                    ? SharedCadastroCopyAfterAcceptException.message
                    : userFacingError(
                        _error,
                        action: 'Não foi possível vincular',
                      ),
                style: const TextStyle(color: Color(0xFFFF3B30)),
              ),
            ],
            if (_links.isNotEmpty) ...[
              const SizedBox(height: 16),
              const Text('Já liberado para você'),
              const SizedBox(height: 8),
              for (final client in _links)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    '${client.name} · ${_grantedLabel(client.link.share)}',
                  ),
                ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Fechar'),
        ),
        FilledButton(
          onPressed: _submitting ? null : _accept,
          child: Text(_submitting ? 'Vinculando…' : 'Vincular'),
        ),
      ],
    );
  }
}

String _grantedLabel(ProducerShareSelection share) {
  final parts = <String>[
    if (share.farms) 'fazendas',
    if (share.fields) 'talhões',
    if (share.occurrences) 'ocorrências',
    if (share.reports) 'relatórios',
  ];
  return parts.isEmpty ? 'nenhum dado' : parts.join(', ');
}
