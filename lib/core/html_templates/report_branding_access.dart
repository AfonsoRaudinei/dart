/// Quem pode pôr a própria marca nos relatórios (ADR-012, Adendo 3).
///
/// Logo do emissor e arte da faixa do topo entram no HTML, no PDF e na capa
/// do PPT só em plano pago ativo (Bronze, Prata ou Ouro) ou conta admin. No
/// plano gratuito, ou com o plano vencido, os relatórios saem com a marca
/// padrão do SoloForte. A marca salva não é apagada: volta quando o plano
/// volta.
///
/// O app publica o direito em [configure] a partir do plano; os renderers
/// só leem [allowed]. Não depende de nenhum módulo de domínio.
class ReportBrandingAccess {
  ReportBrandingAccess._();

  static bool _allowed = false;

  /// Marca própria liberada. Falso até o plano ser lido.
  static bool get allowed => _allowed;

  static void configure({required bool allowed}) => _allowed = allowed;
}
