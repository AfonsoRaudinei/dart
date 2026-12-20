import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:soloforte_app/core/constants/layout_constants.dart';
import 'package:soloforte_app/core/router/app_routes.dart';
import 'package:soloforte_app/ui/components/premium/premium_card.dart';
import 'package:soloforte_app/ui/components/premium/premium_page_title.dart';
import 'package:soloforte_app/ui/components/premium/premium_motion.dart';
import 'package:soloforte_app/ui/theme/premium/design_tokens.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../domain/entities/feedback_impact.dart';
import '../../domain/entities/feedback_module.dart';
import '../../domain/entities/feedback_stats.dart';
import '../../domain/entities/feedback_type.dart';
import '../controllers/feedback_controller.dart';
import '../controllers/feedback_state.dart';
import '../widgets/feedback_history_card.dart';
import '../widgets/feedback_step_widgets.dart';
import '../widgets/feedback_success_view.dart';
import '../widgets/feedback_visuals.dart';

const _supportEmail = 'suporte@soloforte.com';
const _messageMaxLength = 500;
const _messageMinLength = 12;

enum _Step { type, module, impact, message }

/// Uma pergunta por vez: cada resposta recolhe em uma linha e abre a próxima.
class FeedbackScreen extends ConsumerStatefulWidget {
  const FeedbackScreen({super.key});

  @override
  ConsumerState<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends ConsumerState<FeedbackScreen> {
  final _messageController = TextEditingController();
  final _messageFieldKey = GlobalKey<FormFieldState<String>>();
  final _activeStepKey = GlobalKey();

  FeedbackType? _type;
  FeedbackModule? _module;
  FeedbackImpact? _impact;

  /// Pergunta reaberta pelo usuário em "Alterar".
  _Step? _editing;

  /// Depois da primeira tentativa inválida, os erros acompanham a correção.
  AutovalidateMode _autovalidateMode = AutovalidateMode.disabled;

  _Step get _activeStep {
    if (_editing != null) return _editing!;
    if (_type == null) return _Step.type;
    if (_module == null) return _Step.module;
    if (_impact == null) return _Step.impact;
    return _Step.message;
  }

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  void _goTo(VoidCallback change) {
    HapticFeedback.selectionClick();
    FocusScope.of(context).unfocus();
    setState(change);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final stepContext = _activeStepKey.currentContext;
      if (stepContext == null || !stepContext.mounted) return;
      final stepHeight = stepContext.size?.height ?? 0;
      final viewport = Scrollable.of(stepContext).position.viewportDimension;
      // Só rola se precisar; pergunta maior que a tela começa pelo título.
      final policies = stepHeight > viewport
          ? const [ScrollPositionAlignmentPolicy.explicit]
          : const [
              ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
              ScrollPositionAlignmentPolicy.keepVisibleAtStart,
            ];
      for (final policy in policies) {
        Scrollable.ensureVisible(
          stepContext,
          alignmentPolicy: policy,
          duration: MediaQuery.disableAnimationsOf(stepContext)
              ? Duration.zero
              : const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  void _selectType(FeedbackType type) => _goTo(() {
    _type = type;
    if (!type.impactOptions.contains(_impact)) _impact = null;
    _editing = null;
  });

  void _submit() {
    FocusScope.of(context).unfocus();
    if (!_messageFieldKey.currentState!.validate()) {
      setState(() => _autovalidateMode = AutovalidateMode.always);
      return;
    }
    ref
        .read(feedbackControllerProvider.notifier)
        .submitFeedback(
          type: _type!,
          module: _module!,
          impact: _impact!,
          message: _messageController.text,
        );
  }

  void _sendAnother() {
    ref.read(feedbackControllerProvider.notifier).reset();
    setState(() {
      _autovalidateMode = AutovalidateMode.disabled;
      _type = null;
      _module = null;
      _impact = null;
      _editing = null;
      _messageController.clear();
    });
  }

  Future<void> _openSupportEmail() async {
    final subject = Uri.encodeComponent('Feedback SoloForte');
    final body = Uri.encodeComponent(_messageController.text.trim());
    final uri = Uri.parse('mailto:$_supportEmail?subject=$subject&body=$body');
    final didLaunch = await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
    );
    if (!didLaunch && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Não foi possível abrir o app de e-mail')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(feedbackControllerProvider, (previous, next) {
      if (next.isSuccess && previous?.isSuccess != true) {
        HapticFeedback.mediumImpact();
      }
    });
    final formState = ref.watch(feedbackControllerProvider);

    return Scaffold(
      backgroundColor: context.premiumBackground,
      body: SafeArea(
        child: formState.isSuccess
            ? FeedbackSuccessView(
                onBackToMap: () {
                  context.go(AppRoutes.map);
                  ref.read(feedbackControllerProvider.notifier).reset();
                },
                onSendAnother: _sendAnother,
              )
            : _buildFlow(formState),
      ),
    );
  }

  Widget _buildFlow(FeedbackFormState formState) {
    final steps = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final step in _Step.values) ..._buildStep(step, formState),
      ],
    );

    return SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        kFabSafeArea + MediaQuery.paddingOf(context).bottom + 24,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Feedback', style: premiumPageTitleStyle(context)),
          const SizedBox(height: 6),
          Text(
            'Sua opinião melhora o SoloForte. Leva menos de um minuto.',
            style: TextStyle(
              fontSize: 15,
              height: 1.35,
              color: context.premiumTextSecondary,
            ),
          ),
          const SizedBox(height: 20),
          FeedbackProgress(
            current: _activeStep.index + 1,
            total: _Step.values.length,
          ),
          const SizedBox(height: 24),
          if (MediaQuery.disableAnimationsOf(context))
            steps
          else
            AnimatedSize(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              clipBehavior: Clip.none,
              child: steps,
            ),
          // Depois que o usuário começa, só as perguntas ficam na tela.
          if (_type == null) ...[const SizedBox(height: 20), _buildHistory()],
          const SizedBox(height: 12),
          Center(
            child: TextButton.icon(
              onPressed: _openSupportEmail,
              icon: const Icon(Icons.mail_outline, size: 18),
              label: const Text('Prefiro falar por e-mail'),
              style: TextButton.styleFrom(
                foregroundColor: context.premiumTextSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistory() {
    final stats = ref.watch(feedbackStatsProvider);
    return stats.when(
      data: _historyCard,
      loading: () => const SizedBox(
        height: 116, // mesma altura do cartão: evita salto ao carregar
        child: Center(child: CircularProgressIndicator.adaptive()),
      ),
      error: (_, __) => _historyCard(FeedbackStats.unavailable()),
    );
  }

  Widget _historyCard(FeedbackStats stats) => PremiumEntrance(
    index: 3,
    child: FeedbackHistoryCard(
      stats: stats,
      onRetry: () => ref.invalidate(feedbackStatsProvider),
    ),
  );

  List<Widget> _buildStep(_Step step, FeedbackFormState formState) {
    if (step == _activeStep) {
      final (title, content) = _question(step, formState);
      return [
        KeyedSubtree(
          key: _activeStepKey,
          child: Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 14),
            child: PremiumEntrance(
              key: ValueKey(step),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 21,
                        height: 1.2,
                        fontWeight: FontWeight.w700,
                        color: context.premiumTextPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  content,
                ],
              ),
            ),
          ),
        ),
      ];
    }
    final answer = _answer(step);
    if (answer == null) return const [];
    return [
      Padding(
        key: ValueKey('answer-$step'),
        padding: const EdgeInsets.only(bottom: 10),
        child: PremiumEntrance(
          child: FeedbackAnswerRow(
            icon: answer.icon,
            color: answer.color,
            question: answer.question,
            answer: answer.text,
            onEdit: formState.isSubmitting
                ? null
                : () => _goTo(() => _editing = step),
          ),
        ),
      ),
    ];
  }

  ({IconData icon, Color color, String question, String text})? _answer(
    _Step step,
  ) {
    final type = _type;
    if (type == null) return null;
    return switch (step) {
      _Step.type => (
        icon: type.icon,
        color: type.color(context),
        question: 'Tipo',
        text: type.label,
      ),
      _Step.module when _module != null => (
        icon: _module!.icon,
        color: context.themeAccent,
        question: 'Área do app',
        text: _module!.label,
      ),
      _Step.impact when _impact != null => (
        icon: _impact!.icon,
        color: _impact!.color(context, type),
        question: 'Impacto',
        text: _impact!.label,
      ),
      _ => null,
    };
  }

  (String, Widget) _question(_Step step, FeedbackFormState formState) {
    return switch (step) {
      _Step.type => ('O que você quer contar?', _buildTypeOptions()),
      _Step.module => (_type!.moduleQuestion, _buildModuleOptions()),
      _Step.impact => (_type!.impactQuestion, _buildImpactOptions(_type!)),
      _Step.message => (
        _type!.messageQuestion,
        _buildMessage(_type!, formState),
      ),
    };
  }

  Widget _optionList(List<Widget> options) => Column(
    children: [
      for (final (i, option) in options.indexed) ...[
        if (i > 0) const SizedBox(height: 12),
        PremiumEntrance(index: i, child: option),
      ],
    ],
  );

  Widget _buildTypeOptions() => _optionList([
    for (final type in FeedbackType.values)
      FeedbackOption(
        icon: type.icon,
        color: type.color(context),
        title: type.optionTitle,
        description: type.optionDescription,
        isSelected: _type == type,
        onTap: () => _selectType(type),
      ),
  ]);

  Widget _buildImpactOptions(FeedbackType type) => _optionList([
    for (final impact in type.impactOptions)
      FeedbackOption(
        icon: impact.icon,
        color: impact.color(context, type),
        title: impact.label,
        description: type.impactDescription(impact),
        isSelected: _impact == impact,
        onTap: () => _goTo(() {
          _impact = impact;
          _editing = null;
        }),
      ),
  ]);

  Widget _buildModuleOptions() {
    final options = [
      for (final module in FeedbackModule.selectable)
        FeedbackOption(
          icon: module.icon,
          color: context.themeAccent,
          title: module.label.replaceAll('/', ' / '),
          isSelected: _module == module,
          onTap: () => _goTo(() {
            _module = module;
            _editing = null;
          }),
        ),
    ];
    return _optionList([
      for (var i = 0; i < options.length; i += 2)
        Row(
          children: [
            Expanded(child: options[i]),
            const SizedBox(width: 12),
            Expanded(
              child: i + 1 < options.length
                  ? options[i + 1]
                  : const SizedBox.shrink(),
            ),
          ],
        ),
    ]);
  }

  Widget _buildMessage(FeedbackType type, FeedbackFormState formState) {
    final accent = context.themeAccent;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PremiumCard(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: TextFormField(
            key: _messageFieldKey,
            controller: _messageController,
            enabled: !formState.isSubmitting,
            autovalidateMode: _autovalidateMode,
            minLines: 5,
            maxLines: 7,
            maxLength: _messageMaxLength,
            textCapitalization: TextCapitalization.sentences,
            style: TextStyle(
              fontSize: 16,
              height: 1.4,
              color: context.premiumTextPrimary,
            ),
            decoration: InputDecoration(
              hintText: type.messageHint,
              hintMaxLines: 3,
              hintStyle: TextStyle(color: context.premiumTextTertiary),
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              disabledBorder: InputBorder.none,
              errorBorder: InputBorder.none,
              focusedErrorBorder: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
            ),
            validator: (value) {
              final length = value?.trim().characters.length ?? 0;
              if (length == 0) return 'Por favor, escreva sua mensagem';
              if (length < _messageMinLength) {
                return 'Descreva um pouco mais para a gente entender melhor';
              }
              return null;
            },
          ),
        ),
        if (formState.errorMessage != null) ...[
          const SizedBox(height: 14),
          Semantics(
            liveRegion: true,
            child: Text(
              formState.errorMessage!,
              style: TextStyle(color: FeedbackType.bug.color(context)),
            ),
          ),
        ],
        const SizedBox(height: 18),
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(PremiumTokens.borderRadiusMd),
            boxShadow: [
              if (!context.isPremiumDark && !formState.isSubmitting)
                BoxShadow(
                  color: accent.withValues(alpha: 0.25),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
            ],
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 54),
            child: ElevatedButton(
              onPressed: formState.isSubmitting ? null : _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: accent,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(
                    PremiumTokens.borderRadiusMd,
                  ),
                ),
              ),
              child: formState.isSubmitting
                  ? const SizedBox.square(
                      dimension: 24,
                      child: CircularProgressIndicator.adaptive(),
                    )
                  : const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.send_rounded, size: 20),
                        SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'Enviar feedback',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ],
    );
  }
}
