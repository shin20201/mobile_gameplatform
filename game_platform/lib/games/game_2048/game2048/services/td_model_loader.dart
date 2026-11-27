import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;

/// 앱에 포함된 Guei 학습 모델(TDQ3, gzip)을 읽는다.
///
/// 모델은 `tools/td` 의 도구가 줄여서 만든 파일이며, 해석은 [AiWorker] 가 Isolate 안에서 한다.
abstract final class TdModelLoader {
  /// Guei(OTD+TC) 방식으로 학습한 8패턴 모델
  static const gueiAsset = 'assets/models/td8x6.tdq3.gz';

  static Future<Uint8List> loadGuei() async {
    final data = await rootBundle.load(gueiAsset);
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }
}
