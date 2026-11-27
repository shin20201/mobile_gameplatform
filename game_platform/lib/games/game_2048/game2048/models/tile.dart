/// 보드 위의 타일 하나.
///
/// [id]는 타일의 정체성이다. 위젯 트리에서 같은 타일을 같은 위젯으로 추적해
/// 슬라이드 애니메이션을 만들기 위해 사용한다. 병합되면 새 id를 가진 타일이 생긴다.
class Tile {
  const Tile({
    required this.id,
    required this.value,
    required this.row,
    required this.col,
    this.isNew = false,
    this.isMerged = false,
  });

  final int id;
  final int value;
  final int row;
  final int col;

  /// 이번 이동에서 새로 생성된 타일 (등장 애니메이션 대상)
  final bool isNew;

  /// 이번 이동에서 두 타일이 합쳐져 만들어진 타일 (병합 애니메이션 대상)
  final bool isMerged;

  /// 같은 타일을 다른 칸으로 옮긴 복사본. 애니메이션 플래그는 초기화된다.
  Tile movedTo(int row, int col) =>
      Tile(id: id, value: value, row: row, col: col);

  Map<String, dynamic> toJson() => {'id': id, 'v': value, 'r': row, 'c': col};

  factory Tile.fromJson(Map<String, dynamic> json) => Tile(
    id: json['id'] as int,
    value: json['v'] as int,
    row: json['r'] as int,
    col: json['c'] as int,
  );
}
