import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:soloforte_app/core/contracts/i_ndvi_field_cache_retarget.dart';

import '../presentation/providers/ndvi_providers.dart';

class NdviFieldCacheRetargetAdapter implements INdviFieldCacheRetarget {
  NdviFieldCacheRetargetAdapter(this._ref);

  final Ref _ref;

  @override
  Future<void> retargetFieldCache(String fromFieldId, String toFieldId) {
    return _ref
        .read(ndviRepositoryProvider)
        .retargetFieldCache(fromFieldId, toFieldId);
  }
}