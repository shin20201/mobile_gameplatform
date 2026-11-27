import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:share_plus/share_plus.dart';

/// 화면의 위젯을 이미지로 캡처해서 공유한다.
class ShareService {
  const ShareService();

  /// [boundaryKey]가 붙은 RepaintBoundary를 PNG 바이트로 렌더링한다.
  Future<Uint8List> capturePng(
    GlobalKey boundaryKey, {
    double pixelRatio = 3,
  }) async {
    final boundary =
        boundaryKey.currentContext?.findRenderObject()
            as RenderRepaintBoundary?;
    if (boundary == null) {
      throw StateError('캡처할 위젯을 찾을 수 없습니다.');
    }
    final image = await boundary.toImage(pixelRatio: pixelRatio);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (data == null) throw StateError('이미지 변환에 실패했습니다.');
    return data.buffer.asUint8List();
  }

  /// 캡처한 이미지를 임시 파일로 저장하고 시스템 공유 시트를 띄운다.
  Future<void> shareImage(Uint8List png, {required String text}) async {
    final dir = await Directory.systemTemp.createTemp('game2048_share');
    final file = File('${dir.path}/2048_score.png');
    await file.writeAsBytes(png);
    await SharePlus.instance.share(
      ShareParams(
        text: text,
        files: [XFile(file.path, mimeType: 'image/png')],
      ),
    );
  }
}
