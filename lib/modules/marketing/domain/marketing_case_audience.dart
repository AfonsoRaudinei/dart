/// Quem viu um case. Só o autor recebe (ADR-086).
class MarketingCaseViewer {
  const MarketingCaseViewer({required this.name, required this.lastViewedAt});

  static const unnamed = 'Usuário sem nome';

  final String name;
  final DateTime lastViewedAt;

  static MarketingCaseViewer? _fromJson(Object? json) {
    if (json is! Map) return null;
    final lastViewedAt = DateTime.tryParse('${json['last_viewed_at']}');
    if (lastViewedAt == null) return null;
    final name = json['name'] is String ? (json['name'] as String).trim() : '';
    return MarketingCaseViewer(
      // E-mail nunca vai para a tela, mesmo que o servidor devolva um.
      name: name.isEmpty || name.contains('@') ? unnamed : name,
      lastViewedAt: lastViewedAt,
    );
  }
}

class MarketingCaseAudience {
  const MarketingCaseAudience({
    required this.total,
    required this.anonymous,
    required this.viewers,
  });

  /// Pessoas, somando identificadas e não identificadas. Não conta o autor.
  final int total;
  final int anonymous;
  final List<MarketingCaseViewer> viewers;

  /// `null` quando quem pediu não é o autor ou a resposta veio fora do formato.
  static MarketingCaseAudience? fromJson(Object? json) {
    if (json is! Map) return null;
    final total = json['total'];
    final anonymous = json['anonymous'];
    final viewers = json['viewers'];
    if (total is! num || anonymous is! num || viewers is! List) return null;
    return MarketingCaseAudience(
      total: total.toInt(),
      anonymous: anonymous.toInt(),
      viewers: viewers
          .map(MarketingCaseViewer._fromJson)
          .nonNulls
          .toList(growable: false),
    );
  }
}
