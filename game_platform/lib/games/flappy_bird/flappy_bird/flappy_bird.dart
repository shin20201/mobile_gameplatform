/// Flappy Bird 게임 모듈의 공개 진입점.
///
/// 통합 앱에서는 이 파일만 import 하면 됩니다. src/ 안의 클래스는 외부에 노출하지 않아
/// 다른 팀원 게임의 클래스 이름과 겹쳐도 충돌하지 않습니다.
library;

export '../src/flappy_bird_game.dart' show FlappyBirdGame;
