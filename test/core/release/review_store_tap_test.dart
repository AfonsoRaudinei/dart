import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/constants/external_links.dart';
import 'package:soloforte_app/core/release/review_store_tap.dart';

void main() {
  test('sem toque pendente não abre a loja', () async {
    var launches = 0;
    var marks = 0;
    await consumeReviewStoreTap(
      takeTap: () async => false,
      launch: (_) async {
        launches++;
        return true;
      },
      markOpened: () async {
        marks++;
      },
    );
    expect(launches, 0);
    expect(marks, 0);
  });

  test('toque abre a ficha da App Store e marca a abertura', () async {
    Uri? opened;
    var marks = 0;
    await consumeReviewStoreTap(
      takeTap: () async => true,
      launch: (uri) async {
        opened = uri;
        return true;
      },
      markOpened: () async {
        marks++;
      },
    );

    expect(opened, Uri.parse(ExternalLinks.appStoreWriteReview));
    expect(marks, 1);
  });

  test('falha ao abrir a loja ainda marca a abertura', () async {
    var marks = 0;
    await consumeReviewStoreTap(
      takeTap: () async => true,
      launch: (_) async {
        throw StateError('loja');
      },
      markOpened: () async {
        marks++;
      },
    );
    expect(marks, 1);
  });
}
